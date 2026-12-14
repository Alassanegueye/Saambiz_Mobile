import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/core/connection/garde_reponse.dart';
import 'package:saambiz/core/errors/message_erreur.dart';

/// Adaptateur qui rend exactement le corps et le `Content-Type` qu'on lui
/// donne, afin de rejouer les réponses qu'un serveur — ou un intermédiaire —
/// envoie réellement quand les choses tournent mal.
class _Adaptateur implements HttpClientAdapter {
  final String corps;
  final String? type;
  final int statut;

  _Adaptateur(
    this.corps, {
    this.type = Headers.jsonContentType,
    this.statut = 200,
  });

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    corps,
    statut,
    headers: {
      if (type != null) Headers.contentTypeHeader: [type!],
    },
  );

  @override
  void close({bool force = false}) {}
}

Dio _clientAvecGarde(_Adaptateur adaptateur) {
  final dio = Dio(BaseOptions(baseUrl: 'https://api.test/saambiz/v1'));
  dio.httpClientAdapter = adaptateur;
  dio.interceptors.add(GardeReponse());
  return dio;
}

void main() {
  /// Ce que faisaient les datasources : un transtypage sec, qui lève un
  /// `TypeError` que Dio N'ENCAPSULE PAS. Il ne devenait donc jamais une
  /// `DioException`, `messageErreurReseau` ne le voyait pas, et l'utilisateur
  /// lisait « Une erreur inattendue s'est produite ».
  Map<String, dynamic> commeAvant(Response<dynamic> r) =>
      r.data as Map<String, dynamic>;

  group('La garde refuse ce qui n\'est pas du JSON', () {
    test('une page de portail wifi servie en HTTP 200', () async {
      // Hôtel, aéroport, cybercafé : le portail intercepte l'appel et répond
      // sa page de connexion, avec un 200. C'est le cas le plus fréquent.
      final dio = _clientAvecGarde(
        _Adaptateur(
          '<!DOCTYPE html><html><body>Connectez-vous au wifi</body></html>',
          type: 'text/html; charset=utf-8',
        ),
      );

      try {
        final r = await dio.get<dynamic>('/account/me');
        fail('la garde a laissé passer du HTML : ${commeAvant(r)}');
      } on DioException catch (e) {
        final inattendue = e.error;
        expect(inattendue, isA<ReponseInattendue>());
        expect((inattendue as ReponseInattendue).ressembleAUnePageWeb, isTrue);

        // Et surtout : le message dit quoi FAIRE.
        final message = messageErreurReseau(e);
        expect(message, contains('wifi'));
        expect(message, contains('navigateur'));
        expect(message, isNot(contains('inattendue')));
      }
    });

    test('une page d\'erreur Nginx annoncée en text/html', () async {
      final dio = _clientAvecGarde(
        _Adaptateur(
          '<html><head><title>502 Bad Gateway</title></head></html>',
          type: 'text/html',
          statut: 200,
        ),
      );

      await expectLater(
        dio.get<dynamic>('/account/me'),
        throwsA(isA<DioException>()),
      );
    });

    test('du texte brut là où du JSON est annoncé', () async {
      final dio = _clientAvecGarde(
        _Adaptateur('service indisponible', type: 'text/plain'),
      );

      try {
        await dio.get<dynamic>('/account/me');
        fail('la garde a laissé passer du texte brut');
      } on DioException catch (e) {
        expect(e.error, isA<ReponseInattendue>());
        expect(messageErreurReseau(e), contains('réponse inattendue'));
      }
    });

    test('un corps JSON tronqué donne un conseil utile', () async {
      // Connexion coupée en pleine réception : Dio échoue sur une
      // FormatException. Le bon conseil est de réessayer, pas de vérifier son
      // réseau — la requête est bien partie et bien arrivée.
      final dio = _clientAvecGarde(_Adaptateur('{"nom":"Fatou","bouti'));

      try {
        await dio.get<dynamic>('/account/me');
        fail('un corps tronqué a été accepté');
      } on DioException catch (e) {
        expect(messageErreurReseau(e), contains('incomplète'));
      }
    });
  });

  group('La garde ne gêne pas ce qui est légitime', () {
    test('un objet JSON passe', () async {
      final dio = _clientAvecGarde(_Adaptateur('{"nom":"Fatou"}'));
      final r = await dio.get<dynamic>('/account/me');
      expect(commeAvant(r)['nom'], 'Fatou');
    });

    test('un tableau JSON passe', () async {
      final dio = _clientAvecGarde(_Adaptateur('[{"id":"1"}]'));
      final r = await dio.get<dynamic>('/acheteurs/liste-produits');
      expect(r.data, isA<List<dynamic>>());
    });

    test('un corps vide sur un DELETE passe', () async {
      // `DELETE /account/me` et les retraits de photo ne répondent rien. En
      // faire une erreur casserait la suppression de compte.
      final dio = _clientAvecGarde(_Adaptateur('', statut: 200));
      final r = await dio.delete<dynamic>('/account/me');
      expect(r.statusCode, 200);
    });

    test('un téléchargement binaire n\'est pas contrôlé', () async {
      // L'image d'une notification passe par son propre client, mais la garde
      // doit de toute façon s'écarter dès que la réponse n'est pas du JSON
      // par construction.
      final dio = _clientAvecGarde(
        _Adaptateur('\u0089PNG binaire', type: 'image/png'),
      );
      final r = await dio.get<dynamic>(
        '/image',
        options: Options(responseType: ResponseType.bytes),
      );
      expect(r.statusCode, 200);
    });
  });

  group('Les aides de désérialisation échouent proprement', () {
    final requete = RequestOptions(path: '/account/me');

    test(
      'objetJson sur un tableau donne une DioException, pas un TypeError',
      () {
        final reponse = Response<dynamic>(
          requestOptions: requete,
          data: [1, 2, 3],
          statusCode: 200,
        );
        expect(() => objetJson(reponse), throwsA(isA<DioException>()));
        expect(() => objetJson(reponse), isNot(throwsA(isA<TypeError>())));
      },
    );

    test('objetJson sur un objet rend la Map', () {
      final reponse = Response<dynamic>(
        requestOptions: requete,
        data: {'nom': 'Fatou'},
        statusCode: 200,
      );
      expect(objetJson(reponse)['nom'], 'Fatou');
    });

    test('listeJson défait les enveloppes du backend', () {
      final reponse = Response<dynamic>(
        requestOptions: requete,
        data: {
          'produits': [1, 2],
        },
        statusCode: 200,
      );
      expect(listeJson(reponse, reponse.data['produits']), [1, 2]);
      expect(listeJson(reponse, reponse.data), [1, 2]);
    });

    test('listeJson ne déguise pas un changement de contrat en liste vide', () {
      // Rendre `[]` afficherait un écran vide sans erreur, et personne ne
      // saurait que le serveur a changé de forme.
      final reponse = Response<dynamic>(
        requestOptions: requete,
        data: {'inattendu': 'autre chose'},
        statusCode: 200,
      );
      expect(
        () => listeJson(reponse, reponse.data),
        throwsA(isA<DioException>()),
      );
    });

    test('sousObjetJson nomme la clé fautive', () {
      // Le message d'un sous-objet doit dire LAQUELLE des clés a changé de
      // forme : « objet attendu » tout court n'aide personne à trouver la
      // route en cause dans un journal.
      final reponse = Response<dynamic>(
        requestOptions: requete,
        data: {'boutique': 'fermée'},
        statusCode: 200,
      );
      try {
        sousObjetJson(reponse, reponse.data['boutique'], 'boutique');
        fail('aucune erreur');
      } on DioException catch (e) {
        expect(e.message, contains('boutique'));
        expect(e.message, contains('String'));
        expect(e.message, contains('/account/me'));
        expect(e.error, isA<ReponseInattendue>());
      }
    });

    test('sousObjetJson rend la Map d\'un sous-objet légitime', () {
      final reponse = Response<dynamic>(
        requestOptions: requete,
        data: {
          'boutique': {'nom': 'Chez Fatou'},
        },
        statusCode: 200,
      );
      expect(
        sousObjetJson(reponse, reponse.data['boutique'], 'boutique')['nom'],
        'Chez Fatou',
      );
    });

    test('sousObjetJson sur une clé absente échoue proprement', () {
      final reponse = Response<dynamic>(
        requestOptions: requete,
        data: const <String, dynamic>{},
        statusCode: 200,
      );
      expect(
        () => sousObjetJson(reponse, reponse.data['produit'], 'produit'),
        throwsA(isA<DioException>()),
      );
    });
  });
}

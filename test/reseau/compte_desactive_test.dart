import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/core/connection/intercepteur_session.dart';

/// Un compte suspendu ou supprimé doit sortir, et un refus d'autorisation
/// ordinaire ne doit PAS faire sortir.
///
/// ## Le cul-de-sac que ces tests ferment
///
/// L'API pose `checkActiveUser` sur tout le catalogue et rend **403** pour un
/// compte dont le `statut` n'est pas `actif`. Le mobile ne fermait la session
/// que sur **401** : l'intercepteur affichait le message du serveur et
/// s'arrêtait là. Comme le jeton d'accès vit une heure, un compte suspendu
/// voyait « Votre compte est désactivé… » sur CHAQUE écran du catalogue
/// pendant tout ce temps — sans bouton, sans issue — avant d'être enfin
/// déconnecté.
///
/// ## Pourquoi la distinction se fait sur la PRÉSENCE du champ `statut`
///
/// L'API rend 403 à sept endroits. Six sont des refus d'autorisation et
/// doivent rester des refus. Seul `checkActiveUser` joint un champ `statut`.
/// Se raccrocher au TEXTE du message casserait à la première reformulation —
/// et le serveur vient justement de réécrire ses messages de refus.
class _Serveur implements HttpClientAdapter {
  final int statut;
  final Map<String, dynamic> corps;
  int appels = 0;

  _Serveur(this.statut, this.corps);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    appels++;
    return ResponseBody.fromString(
      jsonEncode(corps),
      statut,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late List<String?> sorties;
  late int renouvellements;

  Dio client(_Serveur serveur) {
    final dio = Dio(BaseOptions(baseUrl: 'https://api.test/saambiz/v1'));
    dio.httpClientAdapter = serveur;
    dio.interceptors.add(
      IntercepteurSession(
        dio: dio,
        lireJeton: () async => 'JETON',
        renouvelerSession: () async {
          renouvellements++;
          return IssueRenouvellement.sansEffet;
        },
        surSessionRefusee: () {},
        surCompteDesactive: (message) async => sorties.add(message),
      ),
    );
    return dio;
  }

  setUp(() {
    sorties = [];
    renouvellements = 0;
  });

  /// Le corps exact de `checkActiveUser.middleware.js`.
  Map<String, dynamic> corpsCompteInactif(String statut) => {
    'message':
        'Votre compte est désactivé. Veuillez contacter le support ou '
            'réactiver votre compte.',
    'statut': statut,
  };

  group('Un compte non actif ferme la session', () {
    test('un 403 portant un statut ferme la session', () async {
      final serveur = _Serveur(403, corpsCompteInactif('inactif'));
      await expectLater(
        client(serveur).get<dynamic>('/acheteurs/liste-produits'),
        throwsA(isA<DioException>()),
      );

      expect(sorties, hasLength(1));
      // Le message remonté est celui du SERVEUR, non une phrase écrite ici.
      expect(sorties.single, contains('désactivé'));
    });

    test('un compte suspendu ferme aussi la session', () async {
      // `checkActiveUser` refuse tout statut autre qu'`actif` : la valeur
      // elle-même n'est pas une liste fermée côté mobile.
      final serveur = _Serveur(403, corpsCompteInactif('suspendu'));
      await expectLater(
        client(serveur).get<dynamic>('/acheteurs/liste-boutiques'),
        throwsA(isA<DioException>()),
      );
      expect(sorties, hasLength(1));
    });

    test('l\'erreur est tout de même remontée à l\'écran', () async {
      // Sans quoi l'écran en cours resterait à attendre indéfiniment.
      final serveur = _Serveur(403, corpsCompteInactif('inactif'));
      try {
        await client(serveur).get<dynamic>('/acheteurs/produit/42');
        fail('l\'erreur a été avalée');
      } on DioException catch (e) {
        expect(e.response?.statusCode, 403);
      }
    });

    test(
      'quatre appels parallèles ne ferment la session qu\'une fois',
      () async {
        // Un écran de catalogue lance volontiers plusieurs appels d'un coup.
        final serveur = _Serveur(403, corpsCompteInactif('inactif'));
        final dio = client(serveur);
        await Future.wait([
          for (final chemin in [
            '/acheteurs/liste-produits',
            '/acheteurs/liste-boutiques',
            '/acheteurs/produit/1',
            '/acheteurs/boutiques-proches',
          ])
            dio.get<dynamic>(chemin).catchError((Object _) => Response<dynamic>(
                  requestOptions: RequestOptions(path: chemin),
                )),
        ]);

        expect(serveur.appels, 4);
        expect(
          sorties,
          hasLength(1),
          reason: 'autant de nettoyages et de retours à l\'écran de connexion '
              'que d\'appels',
        );
      },
    );

    test('aucun renouvellement n\'est tenté : ce n\'est pas un 401', () async {
      final serveur = _Serveur(403, corpsCompteInactif('inactif'));
      await client(serveur)
          .get<dynamic>('/acheteurs/liste-produits')
          .catchError((Object _) => Response<dynamic>(
                requestOptions: RequestOptions(path: '/x'),
              ));
      expect(renouvellements, 0);
    });
  });

  group('Un refus d\'autorisation ordinaire ne ferme RIEN', () {
    /// Les six autres 403 de l'API, dans leur forme exacte.
    final refusOrdinaires = <String, Map<String, dynamic>>{
      'isVendeur': {'message': 'Accès réservé aux vendeurs'},
      'isAcheteur': {'message': 'Accès réservé aux acheteurs'},
      'isAdmin': {'message': 'Accès réservé aux administrateurs'},
      'requirePermission': {
        'success': false,
        'message': "Vous n'avez pas les droits nécessaires pour cette action.",
      },
      'finAbonnement (rôle)': {'message': 'Accès réservé aux vendeurs'},
      'finAbonnement (expiré)': {
        'message': 'Votre abonnement est expiré. Veuillez payer pour continuer.',
      },
    };

    for (final refus in refusOrdinaires.entries) {
      test('${refus.key} reste un refus', () async {
        final serveur = _Serveur(403, refus.value);
        await expectLater(
          client(serveur).get<dynamic>('/vendeur/ma-boutique'),
          throwsA(isA<DioException>()),
        );
        expect(
          sorties,
          isEmpty,
          reason: 'un vendeur dont l\'abonnement est expiré doit payer, '
              'pas être déconnecté',
        );
      });
    }

    test('un statut « actif » ne ferme pas la session', () async {
      // Garde-fou : `checkActiveUser` n'émet pas ce cas, mais le mobile ne
      // doit pas s'en remettre à cette garantie.
      final serveur = _Serveur(403, {
        'message': 'Autre chose',
        'statut': 'actif',
      });
      await expectLater(
        client(serveur).get<dynamic>('/vendeur/ma-boutique'),
        throwsA(isA<DioException>()),
      );
      expect(sorties, isEmpty);
    });

    test('un statut vide ou non textuel ne ferme pas la session', () async {
      for (final corps in <Map<String, dynamic>>[
        {'message': 'x', 'statut': ''},
        {'message': 'x', 'statut': '   '},
        {'message': 'x', 'statut': 42},
        {'message': 'x', 'statut': null},
      ]) {
        sorties = [];
        final serveur = _Serveur(403, corps);
        await client(serveur)
            .get<dynamic>('/vendeur/ma-boutique')
            .catchError((Object _) => Response<dynamic>(
                  requestOptions: RequestOptions(path: '/x'),
                ));
        expect(sorties, isEmpty, reason: 'corps : $corps');
      }
    });

    test('un 401 garde son chemin de renouvellement', () async {
      // La sortie sur 403 ne doit pas court-circuiter le 401.
      final serveur = _Serveur(401, {'message': 'jeton expiré'});
      await client(serveur)
          .get<dynamic>('/account/me')
          .catchError((Object _) => Response<dynamic>(
                requestOptions: RequestOptions(path: '/x'),
              ));
      expect(renouvellements, 1);
      expect(sorties, isEmpty);
    });
  });

  group('Le discriminant est structurel, pas textuel', () {
    test('le message de « compte désactivé » sans le champ statut ne suffit '
        'pas', () async {
      // Si quelqu'un remplaçait la détection par une comparaison de texte, ce
      // test resterait vert et le suivant tomberait — d'où les deux.
      final serveur = _Serveur(403, {
        'message': 'Votre compte est désactivé. Veuillez contacter le support.',
      });
      await expectLater(
        client(serveur).get<dynamic>('/acheteurs/liste-produits'),
        throwsA(isA<DioException>()),
      );
      expect(sorties, isEmpty);
    });

    test('le champ statut suffit, quel que soit le message', () async {
      // Le serveur vient de réécrire ses messages de refus : la détection ne
      // doit pas en dépendre.
      final serveur = _Serveur(403, {
        'message': 'Formulation entièrement nouvelle, écrite demain.',
        'statut': 'inactif',
      });
      await expectLater(
        client(serveur).get<dynamic>('/acheteurs/liste-produits'),
        throwsA(isA<DioException>()),
      );
      expect(sorties, hasLength(1));
    });
  });
}

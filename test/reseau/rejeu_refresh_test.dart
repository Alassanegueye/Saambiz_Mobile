import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/core/services/comptes_memorises.dart';
import 'package:saambiz/core/services/session_service.dart';
import 'package:saambiz/core/services/token_service.dart';

/// Le jeton de rafraîchissement est à USAGE UNIQUE : le serveur le révoque dès
/// son premier emploi. Le rejouer n'est donc sûr que si l'on est certain que le
/// serveur ne l'a jamais reçu.
///
/// ## Le scénario que ces tests ferment
///
/// Sur un réseau instable, `reprendre()` relançait `/auth/refresh` après un
/// `receiveTimeout`. Or un `receiveTimeout` veut dire que la requête est
/// PARTIE : le serveur l'a peut-être traitée, consommé le jeton et répondu,
/// la réponse s'étant perdue en route. La relance présentait alors un jeton
/// déjà consommé, le serveur répondait 401, et le compte mémorisé perdait sa
/// session pour de bon — l'utilisateur devait retaper son mot de passe alors
/// que rien n'était cassé.
class _ServeurRefresh implements HttpClientAdapter {
  /// La panne que subit le PREMIER appel.
  final DioExceptionType? panne;

  /// Le jeton consommé une fois ne vaut plus rien : le second appel reçoit un
  /// 401, comme le vrai serveur.
  int appels = 0;

  _ServeurRefresh({this.panne});

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    appels++;
    if (appels == 1 && panne != null) {
      throw DioException(requestOptions: options, type: panne!);
    }
    if (appels > 1) {
      return ResponseBody.fromString(
        jsonEncode({'message': 'jeton déjà utilisé'}),
        401,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
    }
    return ResponseBody.fromString(
      jsonEncode({'token': 'neuf', 'refreshToken': 'refresh-neuf'}),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late TokenService jetons;
  late ComptesMemorises comptes;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({
      'jwt_token': 'ancien',
      'refresh_token': 'ancien-refresh',
      'user_id': 'vendeur-1',
    });
    jetons = TokenService(secureStorage: const FlutterSecureStorage());
    comptes = ComptesMemorises(stockage: const FlutterSecureStorage());
  });

  SessionService session(_ServeurRefresh serveur) => SessionService(
    jetons: jetons,
    comptes: comptes,
    dio: Dio()..httpClientAdapter = serveur,
  );

  final compte = CompteMemorise(
    id: 'vendeur-1',
    prenom: 'Fatou',
    nom: 'Ndiaye',
    email: 'fatou@example.sn',
    telephone: '+221770000000',
    role: 'vendeur',
    derniereUtilisation: DateTime(2026, 11, 28),
    refreshToken: 'ancien-refresh',
  );

  group('reprendre() ne rejoue pas un jeton qui a pu être consommé', () {
    test(
      'un receiveTimeout ne déclenche AUCUNE seconde tentative',
      () async {
        // La requête est partie. Rejouer, c'est risquer de présenter un jeton
        // que le serveur vient de révoquer, et de se faire déconnecter.
        final serveur = _ServeurRefresh(
          panne: DioExceptionType.receiveTimeout,
        );
        final resultat = await session(serveur).reprendre(compte);

        expect(
          serveur.appels,
          1,
          reason: 'le jeton à usage unique a été rejoué',
        );
        // Et surtout : la session n'est pas déclarée refusée, donc le compte
        // mémorisé garde son jeton et l'utilisateur peut réessayer.
        expect(resultat, isNot(ResultatRenouvellement.refuse));
        expect(resultat, ResultatRenouvellement.injoignable);
      },
    );

    test('une panne de type unknown ne rejoue pas non plus', () async {
      final serveur = _ServeurRefresh(panne: DioExceptionType.unknown);
      final resultat = await session(serveur).reprendre(compte);

      expect(serveur.appels, 1);
      expect(resultat, isNot(ResultatRenouvellement.refuse));
    });
  });

  group('reprendre() rejoue quand la requête n\'est jamais partie', () {
    test('un connectionTimeout vaut une seconde tentative', () async {
      // La connexion ne s'est pas établie : le serveur n'a rien vu, le jeton
      // est intact. C'est le cas du serveur endormi qui se réveille, et c'est
      // la raison d'être de cette relance.
      final serveur = _ServeurRefresh(
        panne: DioExceptionType.connectionTimeout,
      );
      await session(serveur).reprendre(compte);

      expect(serveur.appels, 2, reason: 'la relance utile a disparu');
    });

    test('une erreur de connexion vaut une seconde tentative', () async {
      final serveur = _ServeurRefresh(
        panne: DioExceptionType.connectionError,
      );
      await session(serveur).reprendre(compte);

      expect(serveur.appels, 2);
    });
  });

  test('renouveler() ne rejoue jamais, quelle que soit la panne', () async {
    // Le chemin principal n'a jamais eu de relance, et ne doit pas en gagner
    // une : il tourne derrière chaque 401 de l'application.
    for (final panne in [
      DioExceptionType.receiveTimeout,
      DioExceptionType.connectionTimeout,
      DioExceptionType.connectionError,
    ]) {
      final serveur = _ServeurRefresh(panne: panne);
      await session(serveur).renouveler();
      expect(serveur.appels, 1, reason: 'relance inattendue sur $panne');
    }
  });
}

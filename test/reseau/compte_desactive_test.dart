import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/core/connection/intercepteur_session.dart';

/// Un compte fermé doit sortir, et un refus d'autorisation ordinaire ne doit
/// PAS faire sortir.
///
/// ## Le cul-de-sac que ces tests ferment
///
/// L'API pose `checkActiveUser` sur tout le catalogue et rend **403** pour un
/// compte supprimé ou suspendu. Le mobile ne fermait la session que sur
/// **401** : l'intercepteur affichait le message du serveur et s'arrêtait là.
/// Comme le jeton d'accès vit une heure, le compte voyait son refus sur CHAQUE
/// écran du catalogue pendant tout ce temps — sans bouton, sans issue.
///
/// ## Pourquoi l'aiguillage porte sur `code`
///
/// Le premier correctif s'appuyait sur le champ `statut`, et c'était faux dans
/// deux cas réels que ces tests figent :
///
///  * `COMPTE_SUPPRIME` envoie `statut: req.user.statut ?? null` — donc `null`
///    quand la colonne est vide ;
///  * « activer » un compte depuis l'administration fait
///    `update({ statut: 'actif' })` sans toucher `compteSupprime`, si bien
///    qu'un compte supprimé puis réactivé porte `compteSupprime = true` ET
///    `statut = 'actif'`.
///
/// Dans les deux cas l'ancien critère ignorait le 403.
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

  Future<void> appeler(Dio dio, String chemin) =>
      dio.get<dynamic>(chemin).then<void>((_) {}).catchError((Object _) {});

  group('Un compte supprimé ferme la session', () {
    /// Le corps exact de la branche « compte supprimé », qui joint
    /// `statut: req.user.statut ?? null`.
    Map<String, dynamic> corpsSupprime(Object? statut) => {
      'success': false,
      'code': 'COMPTE_SUPPRIME',
      'message': 'Ce compte a été supprimé.',
      'statut': statut,
    };

    test(
      'avec un statut NUL — le cas que l\'ancien critère ignorait',
      () async {
        // `statut: req.user.statut ?? null` : la colonne `statut` accepte NULL
        // sur une base qui a vécu.
        final serveur = _Serveur(403, corpsSupprime(null));
        await appeler(client(serveur), '/acheteurs/liste-produits');

        expect(
          sorties,
          hasLength(1),
          reason: 'un compte supprimé est resté connecté une heure',
        );
        expect(sorties.single, contains('supprimé'));
      },
    );

    test(
      'avec un statut « actif » — supprimé puis réactivé par l\'administration',
      () async {
        // « Activer » fait `update({ statut: 'actif' })` sans toucher
        // `compteSupprime` : le compte porte les deux à la fois.
        final serveur = _Serveur(403, corpsSupprime('actif'));
        await appeler(client(serveur), '/acheteurs/liste-boutiques');

        expect(sorties, hasLength(1));
      },
    );

    test('avec un statut « inactif »', () async {
      final serveur = _Serveur(403, corpsSupprime('inactif'));
      await appeler(client(serveur), '/acheteurs/produit/42');
      expect(sorties, hasLength(1));
    });

    test('avec le champ statut entièrement absent', () async {
      final serveur = _Serveur(403, {
        'success': false,
        'code': 'COMPTE_SUPPRIME',
        'message': 'Ce compte a été supprimé.',
      });
      await appeler(client(serveur), '/acheteurs/liste-produits');
      expect(sorties, hasLength(1));
    });
  });

  group('Un compte suspendu ferme la session', () {
    /// Le corps exact de la branche « suspendu par l'administration ».
    final corpsDesactive = <String, dynamic>{
      'success': false,
      'code': 'COMPTE_DESACTIVE',
      'message':
          'Votre compte est désactivé. Veuillez contacter le support '
          'ou réactiver votre compte.',
      'statut': 'inactif',
    };

    test('le 403 ferme la session', () async {
      final serveur = _Serveur(403, corpsDesactive);
      await appeler(client(serveur), '/acheteurs/liste-produits');
      expect(sorties, hasLength(1));
      // Le message remonté est celui du SERVEUR, non une phrase écrite ici.
      expect(sorties.single, contains('désactivé'));
    });

    test('l\'erreur est tout de même remontée à l\'écran', () async {
      // Sans quoi l'écran en cours resterait à attendre indéfiniment.
      final serveur = _Serveur(403, corpsDesactive);
      try {
        await client(serveur).get<dynamic>('/acheteurs/produit/42');
        fail('l\'erreur a été avalée');
      } on DioException catch (e) {
        expect(e.response?.statusCode, 403);
      }
    });

    test('aucun renouvellement n\'est tenté : ce n\'est pas un 401', () async {
      final serveur = _Serveur(403, corpsDesactive);
      await appeler(client(serveur), '/acheteurs/liste-produits');
      expect(renouvellements, 0);
    });

    test(
      'quatre appels parallèles ne ferment la session qu\'une fois',
      () async {
        // Un écran de catalogue lance volontiers plusieurs appels d'un coup.
        final serveur = _Serveur(403, corpsDesactive);
        final dio = client(serveur);
        await Future.wait([
          for (final chemin in [
            '/acheteurs/liste-produits',
            '/acheteurs/liste-boutiques',
            '/acheteurs/produit/1',
            '/acheteurs/boutiques-proches',
          ])
            appeler(dio, chemin),
        ]);

        expect(serveur.appels, 4);
        expect(sorties, hasLength(1));
      },
    );
  });

  group('Un refus d\'autorisation ordinaire ne ferme RIEN', () {
    /// Les six autres 403 de l'API, dans leur forme exacte. Aucun ne porte de
    /// `code` ni de `statut`.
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
        'message':
            'Votre abonnement est expiré. Veuillez payer pour continuer.',
      },
    };

    for (final refus in refusOrdinaires.entries) {
      test('${refus.key} reste un refus', () async {
        final serveur = _Serveur(403, refus.value);
        await appeler(client(serveur), '/vendeur/ma-boutique');
        expect(
          sorties,
          isEmpty,
          reason:
              'un vendeur dont l\'abonnement est expiré doit payer, '
              'pas être déconnecté',
        );
      });
    }

    test('un code applicatif inconnu ne ferme pas la session', () async {
      // Si l'API gagne un jour un code sur ses refus d'autorisation, il ne
      // doit pas déconnecter : seuls les deux codes de compte fermé le font.
      final serveur = _Serveur(403, {
        'success': false,
        'code': 'DROITS_INSUFFISANTS',
        'message': 'Action interdite.',
      });
      await appeler(client(serveur), '/vendeur/ma-boutique');
      expect(sorties, isEmpty);
    });

    test('un 401 garde son chemin de renouvellement', () async {
      // La sortie sur 403 ne doit pas court-circuiter le 401.
      final serveur = _Serveur(401, {'message': 'jeton expiré'});
      await appeler(client(serveur), '/account/me');
      expect(renouvellements, 1);
      expect(sorties, isEmpty);
    });
  });

  group('Le repli sur « statut » sert les serveurs sans code', () {
    test('le corps EXACT du serveur en production aujourd\'hui', () async {
      // Le middleware réellement déployé tient 19 lignes : il refuse tout ce
      // qui n'est pas `'actif'` et joint `statut`, sans aucun `code`. Le
      // `code` n'arrive qu'avec des commits du back non encore poussés.
      //
      // Ce test est donc le seul qui prouve que l'application gère le serveur
      // qui tourne EN CE MOMENT, et non celui qui viendra. Si quelqu'un
      // supprimait le repli sur `statut` en jugeant le `code` suffisant, c'est
      // ici que ça se verrait — et pas en production, trois semaines plus
      // tard, sur le téléphone d'un compte suspendu qui tourne en rond.
      final serveur = _Serveur(403, {
        'message':
            'Votre compte est désactivé. Veuillez contacter le '
            'support ou réactiver votre compte.',
        'statut': 'inactif',
      });
      await appeler(client(serveur), '/acheteurs/liste-produits');
      expect(sorties, hasLength(1));
    });

    test('un statut non actif, sans code, ferme la session', () async {
      // Ancien critère, conservé pour un serveur pas encore à jour. Aucun des
      // six refus d'autorisation ne porte ce champ, donc ce repli ne peut pas
      // déconnecter quelqu'un à tort.
      final serveur = _Serveur(403, {
        'message': 'Votre compte est désactivé.',
        'statut': 'inactif',
      });
      await appeler(client(serveur), '/acheteurs/liste-produits');
      expect(sorties, hasLength(1));
    });

    test('un statut « actif », vide ou non textuel ne ferme rien', () async {
      for (final corps in <Map<String, dynamic>>[
        {'message': 'x', 'statut': 'actif'},
        {'message': 'x', 'statut': ''},
        {'message': 'x', 'statut': '   '},
        {'message': 'x', 'statut': 42},
        {'message': 'x', 'statut': null},
      ]) {
        sorties = [];
        final serveur = _Serveur(403, corps);
        await appeler(client(serveur), '/vendeur/ma-boutique');
        expect(sorties, isEmpty, reason: 'corps : $corps');
      }
    });
  });

  group('Le discriminant est structurel, jamais textuel', () {
    test('le message de « compte supprimé » seul ne suffit pas', () async {
      // Si quelqu'un remplaçait la détection par une comparaison de texte, ce
      // test tomberait.
      final serveur = _Serveur(403, {
        'success': false,
        'message': 'Ce compte a été supprimé.',
      });
      await appeler(client(serveur), '/acheteurs/liste-produits');
      expect(sorties, isEmpty);
    });

    test('le code suffit, quel que soit le message', () async {
      // Le serveur a déjà réécrit ses messages une fois : la détection ne doit
      // pas en dépendre.
      final serveur = _Serveur(403, {
        'success': false,
        'code': 'COMPTE_DESACTIVE',
        'message': 'Formulation entièrement nouvelle, écrite demain.',
        'statut': 'actif',
      });
      await appeler(client(serveur), '/acheteurs/liste-produits');
      expect(sorties, hasLength(1));
      expect(
        sorties.single,
        'Formulation entièrement nouvelle, écrite demain.',
      );
    });

    test('les deux codes de compte fermé sont bien ceux de l\'API', () {
      // Garde-fou de contrat : si l'API en ajoute un troisième, ce test
      // rappelle qu'il faut le déclarer ici.
      expect(IntercepteurSession.codesCompteFerme, {
        'COMPTE_SUPPRIME',
        'COMPTE_DESACTIVE',
      });
    });
  });
}

import 'package:dio/dio.dart';

import '../utils/app_logger.dart';
import '../utils/journal_sensible.dart';

/// Ce que le renouvellement de session a donné, vu par l'intercepteur.
///
/// Volontairement découplé de `ResultatRenouvellement` : cet intercepteur ne
/// doit rien savoir de `SessionService`, sinon il n'est testable qu'avec toute
/// l'injection de dépendances derrière.
enum IssueRenouvellement {
  /// Nouveaux jetons en place : la requête peut être rejouée.
  renouvele,

  /// Le serveur refuse : il faut repasser par le mot de passe.
  refuse,

  /// Ni l'un ni l'autre (pas de réseau, serveur en panne, aucune session) :
  /// la session reste valable, on ne déconnecte personne.
  sansEffet,
}

/// Pose le jeton sur chaque requête, et renouvelle la session sur un 401.
///
/// Extrait de `injection_container.dart`, où il vivait en `InterceptorsWrapper`
/// anonyme à l'intérieur d'un `registerLazySingleton` : rien ne pouvait
/// l'atteindre depuis un test, alors que c'est la pièce qui décide si
/// l'utilisateur reste connecté ou se retrouve à l'écran de connexion.
///
/// Les dépendances arrivent par fonctions plutôt que par le localisateur de
/// services, pour la même raison.
class IntercepteurSession extends Interceptor {
  /// Le client, pour rejouer la requête après un renouvellement réussi.
  ///
  /// `dio.fetch` REPASSE par les intercepteurs de requête — vérifié — donc la
  /// requête rejouée reçoit bien le nouveau jeton, et non celui qui vient
  /// d'être refusé.
  final Dio dio;

  final Future<String?> Function() lireJeton;
  final Future<IssueRenouvellement> Function() renouvelerSession;

  /// Appelé une seule fois, quand le serveur a refusé le renouvellement :
  /// c'est le moment de ramener à l'écran de connexion.
  final void Function() surSessionRefusee;

  /// Appelé quand le serveur signale que le COMPTE n'est plus actif, et reçoit
  /// le message que le serveur a rédigé pour l'utilisateur.
  final Future<void> Function(String? message) surCompteDesactive;

  /// Une seule sortie de session à la fois.
  ///
  /// Un écran de catalogue lance volontiers quatre ou cinq appels en
  /// parallèle. Sans ce verrou, un compte suspendu déclencherait autant de
  /// nettoyages et autant de retours à l'écran de connexion.
  bool _sortieEnCours = false;

  IntercepteurSession({
    required this.dio,
    required this.lireJeton,
    required this.renouvelerSession,
    required this.surSessionRefusee,
    required this.surCompteDesactive,
  });

  /// Le statut d'un compte que le serveur vient de refuser, ou `null` si ce
  /// 403 n'a rien à voir avec l'état du compte.
  ///
  /// ## Pourquoi la présence du champ, et non le texte du message
  ///
  /// Le serveur rend 403 dans sept cas. Six sont des refus d'AUTORISATION —
  /// `isVendeur`, `isAcheteur`, `isAdmin`, `requirePermission`, et les deux de
  /// `finAbonnement` — et doivent rester des refus : un vendeur qui touche la
  /// ressource d'une autre boutique, ou dont l'abonnement est expiré, n'a pas
  /// à être déconnecté. Il doit payer, ou renoncer.
  ///
  /// Le septième, `checkActiveUser`, dit que le COMPTE lui-même est suspendu
  /// ou supprimé. Lui seul joint un champ `statut` à son corps de réponse —
  /// vérifié sur les sept sites d'émission de l'API. C'est donc la PRÉSENCE de
  /// ce champ qui distingue, pas le texte du message : celui-ci est rédigé
  /// côté serveur et vient d'être réécrit, s'y raccrocher casserait au premier
  /// changement de formulation.
  static String? statutDeCompteRefuse(DioException e) {
    if (e.response?.statusCode != 403) return null;
    final corps = e.response?.data;
    if (corps is! Map) return null;
    final statut = corps['statut'];
    if (statut is! String) return null;
    final nu = statut.trim();
    // `checkActiveUser` n'émet ce champ que pour un statut autre qu'`actif`,
    // mais ne pas s'en remettre à cette garantie coûte une ligne.
    if (nu.isEmpty || nu == 'actif') return null;
    return nu;
  }

  static String? _messageDuServeur(dynamic corps) {
    if (corps is! Map) return null;
    final message = corps['message'];
    if (message is! String) return null;
    final nu = message.trim();
    return nu.isEmpty ? null : nu;
  }

  /// Routes qui s'adressent à quelqu'un qui n'a pas encore de compte.
  ///
  /// Les deux étapes de vérification de l'adresse en font partie : y joindre un
  /// jeton périmé traîné d'une session précédente faisait échouer l'inscription
  /// sur un 401 incompréhensible.
  static const _routesOuvertes = <String>[
    '/auth/login',
    '/auth/register',
    '/auth/inscription/envoyer-code',
    '/auth/inscription/verifier-code',
  ];

  static bool _estRouteOuverte(String chemin) {
    final nu = chemin.split('?')[0].trim();
    return _routesOuvertes.any(nu.endsWith);
  }

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    logDebug('[REQUEST] ${options.method} ${options.path}');
    final data = options.data;
    if (data != null) {
      if (data is FormData) {
        logDebug('FormData fields:');
        for (final champ in data.fields) {
          // Masqué : un envoi multipart porte aussi des champs sensibles, le
          // mot de passe à la création de compte notamment.
          logDebug(
            '${champ.key}: ${masquerChampMultipart(champ.key, champ.value)}',
          );
        }
        for (final fichier in data.files) {
          logDebug('${fichier.key}: ${fichier.value.filename}');
        }
      } else {
        // Masqué : ce corps porte le mot de passe sur /auth/login et le jeton
        // d'identité sur /auth/social.
        logDebug('Body: ${masquerDonneesSensibles(data)}');
      }
    }

    if (!_estRouteOuverte(options.path)) {
      try {
        final jeton = await lireJeton();
        if (jeton != null && jeton.isNotEmpty) {
          options.headers['Authorization'] = 'Bearer $jeton';
          logDebug('Token ajouté à la requête');
        }
      } catch (e) {
        logDebug('Erreur lors de la récupération du token: $e');
      }
    }

    return handler.next(options);
  }

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    final reponse = response;
    // Une réponse acceptée signifie qu'une session vit à nouveau : le verrou
    // de sortie peut se rouvrir pour la prochaine fois.
    _sortieEnCours = false;
    logDebug(
      ' [RESPONSE] ${reponse.statusCode} ${reponse.requestOptions.path}',
    );
    if (reponse.data is Map) {
      // Masqué : la réponse de connexion porte le jeton de session et son
      // jeton de renouvellement.
      logDebug('Data: ${masquerDonneesSensibles(reponse.data)}');
    }
    return handler.next(reponse);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final e = err;
    // VISIBLE EN PRODUCTION. Le reste de ce qui passe ici — corps de requête,
    // réponse, jeton — reste réservé au débogage ; mais une requête qui échoue
    // sur le téléphone d'un vendeur doit laisser une trace, sinon « ça ne
    // marche pas » est tout ce qu'on en saura. Le chemin seul, jamais la
    // charge utile.
    logErreur(
      'appel API en échec : ${e.requestOptions.method} '
      '${e.requestOptions.path} (${e.response?.statusCode ?? e.type})',
      e.message ?? e.type,
    );

    // Compte suspendu ou supprimé : le jeton d'accès reste valide jusqu'à une
    // heure, si bien que l'application affichait « Votre compte est
    // désactivé » sur CHAQUE écran du catalogue pendant tout ce temps, sans
    // bouton ni issue, avant d'être enfin déconnectée. La session se ferme
    // donc ici, et l'erreur continue d'être remontée pour que l'écran en
    // cours ne reste pas à attendre.
    final statut = statutDeCompteRefuse(e);
    if (statut != null) {
      if (!_sortieEnCours) {
        _sortieEnCours = true;
        logErreur(
          'compte non actif ($statut) : fermeture de la session',
          e.response?.statusCode ?? e.type,
        );
        await surCompteDesactive(_messageDuServeur(e.response?.data));
      }
      return handler.next(e);
    }

    final requete = e.requestOptions;
    if (e.response?.statusCode == 401 &&
        !requete.path.contains('/auth/') &&
        requete.extra['relancee'] != true) {
      final issue = await renouvelerSession();
      if (issue == IssueRenouvellement.renouvele) {
        // Un seul rejeu par requête : sans ce drapeau, un serveur qui répond
        // 401 malgré un jeton neuf ferait tourner la paire
        // renouvellement/rejeu sans fin.
        requete.extra['relancee'] = true;
        if (requete.data is FormData) {
          // Un FormData a déjà été lu une fois ; le rejouer tel quel enverrait
          // un corps vide.
          requete.data = (requete.data as FormData).clone();
        }
        try {
          return handler.resolve(await dio.fetch(requete));
        } on DioException catch (erreur) {
          return handler.next(erreur);
        }
      }
      if (issue == IssueRenouvellement.refuse) {
        surSessionRefusee();
      }
    }

    logDebug('Message: ${e.message}');
    if (e.response != null) {
      logDebug('Status: ${e.response!.statusCode}');
      logDebug('Data: ${masquerDonneesSensibles(e.response!.data)}');
    }
    return handler.next(e);
  }
}

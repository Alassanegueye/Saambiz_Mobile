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

  IntercepteurSession({
    required this.dio,
    required this.lireJeton,
    required this.renouvelerSession,
    required this.surSessionRefusee,
  });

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

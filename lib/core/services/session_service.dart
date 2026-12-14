import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../errors/message_erreur.dart';
import '../models/message_serveur.dart';
import 'comptes_memorises.dart';
import 'nettoyage_session.dart';
import 'portee_compte.dart';
import 'token_service.dart';
import '../utils/app_logger.dart';

enum ResultatRenouvellement {
  /// Nouveaux jetons enregistrés.
  renouvele,

  /// Le serveur refuse (session révoquée ou trop ancienne) : il faut se
  /// reconnecter.
  refuse,

  /// Pas de réseau (ou serveur qui ne répond pas) : la session reste
  /// valable, on réessaiera.
  injoignable,

  /// Le serveur a répondu, mais par une erreur (5xx, trop de requêtes) : la
  /// session reste valable, c'est lui qui est en cause, pas le réseau.
  serveurIndisponible,

  /// Aucune session à renouveler (visiteur, ou compte connecté avant que
  /// l'application ne garde ce jeton).
  aucune,
}

/// Garde la session ouverte : le jeton d'accès ne vit qu'une heure, le jeton de
/// rafraîchissement permet d'en obtenir un autre sans redemander le mot de passe.
class SessionService {
  final TokenService jetons;

  /// Sans intercepteur : ces appels ne doivent pas se déclencher eux-mêmes.
  final Dio dio;

  Future<ResultatRenouvellement>? _enCours;

  /// Comptes mémorisés sur l'appareil : leur jeton suit chaque
  /// renouvellement, sinon le choix du compte proposerait une session morte.
  final ComptesMemorises? comptes;

  /// Pour faire suivre au compte repris ses copies locales (panier,
  /// favoris) : sans cela, reprendre un compte depuis l'écran de choix
  /// afficherait le panier du compte précédent.
  final SharedPreferences? prefs;

  SessionService({
    required this.jetons,
    required this.dio,
    this.comptes,
    this.prefs,
  });

  Future<String?> _idCourant() async {
    try {
      return await jetons.secureStorage.read(key: 'user_id');
    } catch (_) {
      return null;
    }
  }

  /// Un seul renouvellement à la fois : le serveur révoque le jeton dès son
  /// premier usage, un second appel simultané serait refusé et couperait la
  /// session alors que tout va bien.
  Future<ResultatRenouvellement> renouveler() {
    return _enCours ??= _renouveler().whenComplete(() => _enCours = null);
  }

  Future<ResultatRenouvellement> _renouveler() async {
    final refresh = await jetons.getRefreshToken();
    if (refresh == null || refresh.isEmpty) {
      return ResultatRenouvellement.aucune;
    }
    try {
      final res = await dio.post(
        '/auth/refresh',
        data: {'refreshToken': refresh},
      );
      final nouveau = res.data['refreshToken']?.toString();
      await jetons.setToken(res.data['token']?.toString());
      await jetons.setRefreshToken(nouveau);
      await comptes?.majJeton(await _idCourant(), nouveau);
      return ResultatRenouvellement.renouvele;
    } on DioException catch (e) {
      final resultat = _classer(e);
      // VISIBLE EN PRODUCTION. Ces appels passent exprès à côté de
      // l'intercepteur — ils ne doivent pas se déclencher eux-mêmes — donc
      // rien d'autre ne les journalise. Or c'est ici que se joue « pourquoi
      // ai-je été déconnecté » : jeton refusé, serveur en panne et réseau
      // coupé ne se corrigent pas de la même façon.
      logErreur(
        'renouvellement de session : $resultat '
        '(${e.response?.statusCode ?? e.type})',
        e.message ?? e.type,
      );
      if (resultat == ResultatRenouvellement.refuse) {
        await fermerSessionLocale();
      }
      return resultat;
    }
  }

  /// Ferme la session SUR LE TÉLÉPHONE, sans rien demander au serveur.
  ///
  /// Deux chemins y mènent, et ils ne doivent pas redivergir — c'est tout le
  /// propos de `nettoyerTracesDuCompte` :
  ///  * le serveur refuse le jeton de rafraîchissement (401 sur
  ///    `/auth/refresh`) : la session était déjà morte ;
  ///  * le serveur signale que le COMPTE n'est plus actif (403 portant un
  ///    `statut`, posé par `checkActiveUser` côté API) : le jeton d'accès est
  ///    encore valide, mais il ne sert plus à rien.
  ///
  /// L'ordre compte : `majJeton` lit `user_id`, que `nettoyerTracesDuCompte`
  /// efface ensuite.
  Future<void> fermerSessionLocale() async {
    await comptes?.majJeton(await _idCourant(), null);
    await jetons.clearToken();
    // Le compte a quitté ce téléphone sans le dire, et ce qu'il y laissait ne
    // doit pas se montrer au visiteur qui reprend l'écran.
    final p = prefs;
    if (p != null) {
      await nettoyerTracesDuCompte(prefs: p, stockage: jetons.secureStorage);
    }
  }

  /// Ce que dit l'échec d'un `/auth/refresh` :
  /// - le serveur refuse le jeton (4xx) → il faut le mot de passe ;
  /// - il répond par une erreur (5xx, 429) → c'est lui, pas le réseau ;
  /// - il ne répond pas → réseau.
  static ResultatRenouvellement _classer(DioException e) {
    final statut = e.response?.statusCode;
    if (statut == null) return ResultatRenouvellement.injoignable;
    if (statut >= 400 && statut < 500 && statut != 408 && statut != 429) {
      return ResultatRenouvellement.refuse;
    }
    return ResultatRenouvellement.serveurIndisponible;
  }

  /// Le serveur hébergé s'endort après un moment sans visite : le premier
  /// appel peut échouer le temps qu'il se réveille. Une seconde tentative
  /// évite d'annoncer un problème de réseau qui n'en est pas un.
  ///
  /// ## Pourquoi la liste est si courte
  ///
  /// Le jeton de rafraîchissement est à USAGE UNIQUE : le serveur le révoque
  /// dès son premier emploi. Rejouer un `/auth/refresh` n'est donc sûr que si
  /// l'on est certain que le serveur ne l'a JAMAIS reçu. Sinon le scénario est
  /// le suivant, et il a été rencontré : sur un réseau instable, le premier
  /// appel aboutit côté serveur, qui consomme le jeton et répond — mais la
  /// réponse se perd en route. La relance présente alors un jeton déjà
  /// consommé, le serveur répond 401, `_classer` le lit comme un `refuse`, et
  /// le compte mémorisé perd sa session pour de bon : l'utilisateur doit
  /// retaper son mot de passe alors que rien n'était cassé.
  ///
  /// Seuls restent donc les échecs survenus AVANT que la requête ne parte :
  ///  * `connectionTimeout` : la connexion ne s'est jamais établie ;
  ///  * `connectionError` : elle a échoué (serveur endormi, DNS, réseau coupé).
  ///
  /// `receiveTimeout` et `unknown` en ont été RETIRÉS : dans les deux cas la
  /// requête est partie, et le serveur a pu la traiter. Mieux vaut annoncer un
  /// problème de réseau — l'utilisateur réessaie, et son jeton est intact — que
  /// de le déconnecter en lui faisant croire que sa session a expiré.
  static bool _vautUneRelance(DioException e) =>
      e.response == null &&
      (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.connectionError);

  /// Revenir sur un compte mémorisé dont la session est restée ouverte : son
  /// jeton de rafraîchissement est échangé contre une session neuve, qui
  /// devient la session courante.
  ///
  /// Rapporte aussi le bandeau d'arrivée écrit par le serveur : pour la
  /// personne, revenir sur son compte est une connexion comme une autre, et
  /// elle doit être accueillie par la même phrase. `accueil: true` le
  /// demande — les renouvellements silencieux de [renouveler] ne le
  /// demandent pas, et n'en coûtent donc rien au serveur.
  ///
  /// `motif` dit pourquoi la reprise a échoué, dans les mots du serveur :
  /// « Vous avez été déconnecté après une semaine sans activité »,
  /// « Cette session a été fermée : son jeton avait déjà été utilisé ». Lui
  /// seul connaît la raison ; l'application la relayait par un « Votre
  /// session a expiré » uniforme qui n'apprenait rien.
  Future<
    ({ResultatRenouvellement etat, MessageServeur? accueil, String? motif})
  >
  reprendre(CompteMemorise compte) async {
    if (!compte.sessionOuverte) {
      return (etat: ResultatRenouvellement.aucune, accueil: null, motif: null);
    }
    try {
      Response res;
      try {
        res = await dio.post(
          '/auth/refresh',
          data: {'refreshToken': compte.refreshToken, 'accueil': true},
        );
      } on DioException catch (e) {
        if (!_vautUneRelance(e)) rethrow;
        await Future<void>.delayed(const Duration(seconds: 2));
        res = await dio.post(
          '/auth/refresh',
          data: {'refreshToken': compte.refreshToken, 'accueil': true},
        );
      }
      final nouveau = res.data['refreshToken']?.toString();
      await jetons.setRefreshToken(nouveau);
      await jetons.secureStorage.write(key: 'user_id', value: compte.id);
      // Les copies locales (panier, favoris) suivent le compte repris.
      final p = prefs;
      if (p != null) await PorteeCompte.definir(p, compte.id);
      await jetons.setToken(res.data['token']?.toString());
      await comptes?.majJeton(compte.id, nouveau);
      return (
        etat: ResultatRenouvellement.renouvele,
        accueil: MessageServeur.depuisJson(
          res.data is Map ? res.data['accueil'] : null,
        ),
        motif: null,
      );
    } on DioException catch (e) {
      final resultat = _classer(e);
      // VISIBLE EN PRODUCTION. Ces appels passent exprès à côté de
      // l'intercepteur — ils ne doivent pas se déclencher eux-mêmes — donc
      // rien d'autre ne les journalise. Or c'est ici que se joue « pourquoi
      // ai-je été déconnecté » : jeton refusé, serveur en panne et réseau
      // coupé ne se corrigent pas de la même façon.
      logErreur(
        'renouvellement de session : $resultat '
        '(${e.response?.statusCode ?? e.type})',
        e.message ?? e.type,
      );
      if (resultat == ResultatRenouvellement.refuse) {
        await comptes?.majJeton(compte.id, null);
      }
      // Le serveur a répondu et refusé : c'est lui qui explique pourquoi.
      // Sans réponse (réseau coupé), il n'a rien dit et il n'y a rien à
      // relayer — l'écran se tait plutôt que d'inventer une raison.
      return (
        etat: resultat,
        accueil: null,
        motif: resultat == ResultatRenouvellement.refuse
            ? messageErreurReseau(e)
            : null,
      );
    }
  }

  /// Déconnexion : le serveur oublie la session. Au mieux : sans réseau, les
  /// jetons sont tout de même effacés du téléphone.
  Future<void> revoquer() async {
    try {
      final token = await jetons.getToken();
      final refresh = await jetons.getRefreshToken();
      if (token == null || refresh == null) return;
      await dio
          .post(
            '/auth/logout',
            data: {'refreshToken': refresh},
            options: Options(headers: {'Authorization': 'Bearer $token'}),
          )
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      /* la déconnexion locale suit de toute façon */
    }
  }

  /// « Retirer ce compte » d'un compte dont la session est restée ouverte :
  /// le serveur la ferme aussi, au mieux (sans réseau, elle expirera).
  Future<void> fermerSessionMemorisee(CompteMemorise compte) async {
    if (!compte.sessionOuverte) return;
    try {
      final res = await dio
          .post('/auth/refresh', data: {'refreshToken': compte.refreshToken})
          .timeout(const Duration(seconds: 4));
      final token = res.data['token']?.toString();
      final refresh = res.data['refreshToken']?.toString();
      if (token == null || refresh == null) return;
      await dio
          .post(
            '/auth/logout',
            data: {'refreshToken': refresh},
            options: Options(headers: {'Authorization': 'Bearer $token'}),
          )
          .timeout(const Duration(seconds: 4));
    } catch (_) {
      /* au mieux */
    }
  }
}

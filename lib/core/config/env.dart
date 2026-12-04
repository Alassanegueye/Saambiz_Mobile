import 'package:flutter/foundation.dart';

/// Configuration de l'application, injectée à la compilation.
///
/// Pourquoi `--dart-define` et non un `.env` embarqué : un fichier déclaré
/// dans `pubspec.yaml` est un asset. Il part tel quel dans l'APK, et
/// n'importe qui peut le lire en dézippant le paquet, `unzip app.apk` suffit.
/// Tout ce qu'on y met est donc public.
///
/// Les valeurs passées par `--dart-define` sont compilées dans le binaire.
/// Ce n'est pas un coffre-fort, un binaire se décompile, mais ça retire la
/// lecture triviale, et surtout ça sort la configuration du dépôt.
///
/// Lancement en développement :
/// ```
/// flutter run \
///   --dart-define=API_BASE_URL=http://10.0.2.2:5000/saambiz/v1 \
///   --dart-define=ENVIRONNEMENT=dev
/// ```
///
/// Compilation de production :
/// ```
/// flutter build apk --release \
///   --dart-define=API_BASE_URL=https://api.saambiz.com/saambiz/v1 \
///   --dart-define=ENVIRONNEMENT=prod
/// ```
///
/// Il n'y a pas d'`EMPREINTES_CERTIFICAT` : l'épinglage de certificat est
/// délibérément absent, voir la décision écrite dans le corps de la classe.
class Env {
  Env._();

  // Environnement
  static const String environnement = String.fromEnvironment(
    'ENVIRONNEMENT',
    defaultValue: 'dev',
  );

  static bool get estProduction => environnement == 'prod';
  static bool get estDeveloppement => !estProduction;

  /// Paiements Orange Money / Wave simulés dans l'application, le temps que
  /// les API des opérateurs soient branchées. Aucun argent ne circule et le
  /// serveur n'est pas appelé. Désactiver avec
  /// `--dart-define=PAIEMENT_SIMULE=false` quand les API seront prêtes.
  static const bool paiementSimule = bool.fromEnvironment(
    'PAIEMENT_SIMULE',
    defaultValue: true,
  );

  // API
  /// Adresse de l'API.
  ///
  /// Le repli vise l'émulateur Android : `10.0.2.2` est l'alias de la machine
  /// hôte vu depuis l'émulateur. Sur un appareil physique il faut passer
  /// l'adresse IP du poste de développement par `--dart-define`.
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    // Adresse de l'API en ligne : un build lancé sans --dart-define ni .env
    // vise la production plutôt qu'un émulateur.
    //
    // L'API tourne sur le VPS, derrière Nginx et Let's Encrypt. L'ancienne
    // adresse Render reste joignable avec sa PROPRE base de données : un build
    // qui la viserait encore enverrait les inscriptions dans un jeu de données
    // que l'administration ne voit pas, sans qu'aucune erreur ne le signale.
    defaultValue: 'https://api.saambiz.com/saambiz/v1',
  );

  /// Vrai si `API_BASE_URL` a réellement été passée par `--dart-define`.
  ///
  /// `String.fromEnvironment` ne permet pas de distinguer « non fournie » de
  /// « fournie avec la valeur par défaut » : il faut `hasEnvironment`.
  static const bool apiBaseUrlCompilee = bool.hasEnvironment('API_BASE_URL');

  static String _apiBaseUrlEffective = apiBaseUrl;

  /// L'adresse que le client HTTP utilise vraiment. **C'est celle-ci qu'il
  /// faut lire**, pas [apiBaseUrl].
  static String get apiBaseUrlEffective => _apiBaseUrlEffective;

  /// Adresse visée par un `flutter run` de développement qui n'a pas passé
  /// `--dart-define=API_BASE_URL=…`. `10.0.2.2` est l'alias de la machine hôte
  /// vu depuis l'émulateur Android.
  ///
  /// Ce repli tenait auparavant dans le fichier `.env`, déclaré en asset dans
  /// `pubspec.yaml` — il partait donc en clair dans l'APK et dans l'IPA, et un
  /// `unzip` suffisait à le lire. Le voici en constante : même service rendu au
  /// poste de développement, plus rien d'embarqué à lire dans le paquet.
  ///
  /// Il est délibérément inatteignable en release, voir [resoudreApiBaseUrl].
  static const String _apiBaseUrlDeveloppement =
      'http://10.0.2.2:5000/saambiz/v1';

  /// Arbitre l'adresse de l'API, une fois pour toutes.
  ///
  /// Trois cas, dans cet ordre :
  ///
  ///   1. `--dart-define=API_BASE_URL=…` fourni, ou build en RELEASE :
  ///      [apiBaseUrl] l'emporte, toujours. C'est lui qui porte la
  ///      configuration de production.
  ///   2. sinon, [repliDeveloppement] s'il est non vide — le paramètre existe
  ///      pour que les tests puissent injecter une adresse.
  ///   3. sinon, [_apiBaseUrlDeveloppement], l'émulateur.
  ///
  /// Pourquoi le cas 1 couvre aussi la release, alors que rien ne peut plus
  /// venir d'un fichier : parce qu'un `flutter build` lancé sans
  /// `--dart-define` doit viser la production, jamais l'émulateur. Une
  /// application publiée qui appellerait `10.0.2.2` n'appellerait rien du tout
  /// sur un vrai téléphone, et sans le moindre message à l'écran.
  ///
  /// [verifier] contrôle la valeur retenue ici, celle qu'emploie réellement le
  /// client HTTP, et non [apiBaseUrl].
  static void resoudreApiBaseUrl([String? repliDeveloppement]) {
    if (apiBaseUrlCompilee || kReleaseMode) {
      _apiBaseUrlEffective = apiBaseUrl;
      return;
    }
    final repli = repliDeveloppement?.trim() ?? '';
    _apiBaseUrlEffective = repli.isNotEmpty
        ? repli
        : _apiBaseUrlDeveloppement;
  }

  static const Duration timeoutConnexion = Duration(seconds: 30);
  static const Duration timeoutReception = Duration(seconds: 60);
  static const Duration timeoutEnvoi = Duration(seconds: 60);

  // Épinglage de certificat : DÉLIBÉRÉMENT ABSENT
  //
  // Il y avait ici `EMPREINTES_CERTIFICAT`, `empreintesCertificat` et
  // `epinglageActif`. Ces trois-là n'étaient lus par AUCUN client HTTP : ni le
  // Dio principal ni celui de SessionService n'ont jamais comparé d'empreinte.
  // Un build lancé avec `--dart-define=EMPREINTES_CERTIFICAT=…` affichait
  // « épinglage : 2 empreinte(s) » dans ses diagnostics et n'épinglait rien.
  // Une protection annoncée qui n'existe pas est pire qu'une absence assumée :
  // quelqu'un lit le drapeau et croit le parc protégé. D'où leur retrait.
  //
  // L'application s'en remet donc à la validation du système, qui N'EST PAS
  // désactivée : `garde_reponse.dart` et le test `test/reseau/tls_jamais_
  // desactive_test.dart` interdisent tout `badCertificateCallback`,
  // `HttpOverrides` ou `SecurityContext` permissif dans `lib/`.
  //
  // ## Pourquoi ne pas épingler, décidé sur la chaîne réelle (28/11/2026)
  //
  // `api.saambiz.com` est servi par **Let's Encrypt**, derrière nginx :
  //
  //   feuille  CN=api.saambiz.com   EC prime256v1  émise le 31/10/2026,
  //                                                expire le 29/01/2027 — 90 j
  //   interm.  Let's Encrypt YE2    EC secp384r1   expire le 02/09/2028
  //   racine   ISRG Root YE ← ISRG Root X2 ← ISRG Root X1
  //
  // Les trois niveaux sont inépinglables ou inutiles :
  //
  //  * la FEUILLE vit 90 jours et sa clé EC est régénérée à chaque
  //    renouvellement (sauf `--reuse-key`) : l'épingler, c'est programmer une
  //    panne totale pour dans 90 jours ;
  //  * l'INTERMÉDIAIRE `YE2` appartient à la hiérarchie « Generation Y »
  //    annoncée par Let's Encrypt le 24/11/2025, qui tire l'intermédiaire AU
  //    HASARD à chaque émission, précisément pour décourager l'épinglage
  //    d'intermédiaire. L'épingler, c'est programmer une panne aléatoire ;
  //  * la RACINE survivrait aux renouvellements, mais n'arrêterait qu'un
  //    attaquant passant par une AUTRE autorité. Quiconque contrôle le DNS ou
  //    l'hôte obtient un certificat Let's Encrypt valide pour ce nom et
  //    traverse le pin sans effort. Le gain réel est quasi nul.
  //
  // S'ajoute le coût du scénario d'échec : l'application est DÉJÀ publiée sur
  // l'App Store et ne porte aucun moyen de désactivation à distance
  // (`URL_CONFIG_APP` est vide par défaut, et un drapeau compilatoire ne se
  // change pas sur un téléphone déjà installé). Le jour où une empreinte ne
  // correspond plus, chaque appareil installé perd l'API, et seul un passage
  // en revue de magasin — plusieurs jours — le répare.
  //
  // ## Ce qu'il faudrait réunir avant d'y revenir
  //
  //  1. un jeu d'empreintes de SECOURS appartenant à une AUTRE autorité, donc
  //     un second certificat commandé et conservé hors Let's Encrypt ;
  //  2. un moyen de désactivation à distance effectif — `/app/config` servi et
  //     consulté au démarrage, portant un drapeau que l'application respecte
  //     AVANT d'ouvrir sa première connexion épinglée ;
  //  3. le SPKI (clé publique), jamais l'empreinte du certificat ;
  //  4. une procédure écrite : qui met les empreintes à jour, à quelle
  //     occasion, et sous quel délai une nouvelle version atteint le parc.
  //
  // Sans les deux premiers points, ne pas activer. C'est la bonne réponse.

  // Mise à jour forcée
  /// Adresse consultée au démarrage pour connaître la version minimale exigée.
  static const String urlConfigApp = String.fromEnvironment(
    'URL_CONFIG_APP',
    defaultValue: '',
  );

  // Connexion Google
  /// Identifiant OAuth du client iOS (Google Cloud → Identifiants → iOS).
  /// Doit aller de pair avec `GOOGLE_REVERSED_CLIENT_ID` dans
  /// `ios/Flutter/Google.xcconfig`. Vide : bouton Google masqué sur iOS.
  static const String googleIosClientId = String.fromEnvironment(
    'GOOGLE_IOS_CLIENT_ID',
    defaultValue: '',
  );

  /// Identifiant OAuth du client « Application Web » : destinataire du jeton
  /// sur Android, où il est obligatoire. Vide : bouton Google masqué sur
  /// Android.
  static const String googleServerClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
    defaultValue: '',
  );

  // Rapports de plantage
  /// Désactivés en débogage : sinon chaque rechargement à chaud pollue la
  /// console Crashlytics de plantages qui n'existent pas en production.
  static bool get crashlyticsActif => estProduction && !kDebugMode;

  /// Contrôle de cohérence, appelé au démarrage.
  ///
  /// Mieux vaut un écran d'erreur explicite au lancement qu'une application
  /// qui tourne en production contre l'API de développement.
  /// À appeler APRÈS [resoudreApiBaseUrl] : le contrôle porte sur l'adresse
  /// réellement employée. Le faire sur [apiBaseUrl] laissait passer une
  /// configuration de production qui appelait ensuite tout autre chose.
  static void verifier() {
    final url = _apiBaseUrlEffective;

    if (url.isEmpty) {
      throw StateError(
        'API_BASE_URL est vide. Passez-la par --dart-define au lancement.',
      );
    }

    if (estProduction) {
      if (url.startsWith('http://')) {
        throw StateError(
          'API_BASE_URL est en HTTP simple en production ($url). '
          'Le trafic passerait en clair.',
        );
      }
      if (url.contains('localhost') ||
          url.contains('10.0.2.2') ||
          RegExp(
            r'//(127\.|192\.168\.|10\.|172\.(1[6-9]|2\d|3[01])\.)',
          ).hasMatch(url)) {
        throw StateError(
          "API_BASE_URL pointe sur une adresse de développement en production "
          '($url).',
        );
      }
    }
  }

  /// Résumé lisible, affiché au démarrage en débogage.
  ///
  /// Pas de ligne « épinglage » : elle annonçait un état que rien
  /// n'appliquait. Voir la décision écrite plus haut.
  static Map<String, Object?> get resume => {
    'environnement': environnement,
    'apiBaseUrl': apiBaseUrl,
    'crashlytics': crashlyticsActif,
  };
}

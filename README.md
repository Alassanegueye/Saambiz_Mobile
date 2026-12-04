# SaamBiz — application mobile

Marketplace sénégalaise : les acheteurs trouvent des boutiques près d'eux, les
vendeurs tiennent leur boutique, leur catalogue, leurs commandes et leur site
public depuis leur téléphone.

Flutter **3.47.6** / Dart **3.13.5**. API : `Saambiz_Back`
(`https://api.saambiz.com/saambiz/v1`).

---

## Ce qu'il faut sur le poste

| | iOS | Android |
|---|---|---|
| Flutter | 3.47.6 | 3.47.6 |
| Xcode | oui | — |
| JDK | — | **17 ou plus** (pour exécuter Gradle) |
| Android SDK | — | plateforme 36, build-tools, NDK 28.2.13676358 |

Le JDK 17 n'est pas le même réglage que `sourceCompatibility = 11` dans
`android/app/build.gradle.kts` : celui-ci dit en quel niveau de langage le
code Kotlin/Java de l'application est compilé, le JDK dit avec quoi Gradle
lui-même tourne. Android Gradle Plugin 8.11 exige 17 pour tourner.

Si `java -version` ne répond rien, rien ne se construira côté Android. Le plus
simple sur macOS :

```bash
brew install --cask temurin@17 android-commandlinetools
```

Puis déclarer le SDK (Gradle le cherche dans cet ordre : `local.properties`,
`ANDROID_HOME`, emplacement par défaut) :

```bash
sdkmanager "platform-tools" "platforms;android-36" "build-tools;36.0.0" "ndk;28.2.13676358"
```

`flutter doctor --android-licenses` accepte les licences, sans quoi la
construction s'arrête dessus.

---

## Configuration : tout passe par `--dart-define`

Rien de sensible n'est écrit dans le dépôt, et **aucun fichier de configuration
ne part dans le paquet**. `lib/core/config/env.dart` lit chaque valeur à la
compilation.

Il y avait un `.env`, déclaré en asset dans `pubspec.yaml` : il partait tel quel
dans l'APK et dans l'IPA, où un `unzip` suffisait à le lire — tout ce qu'on y
mettait était donc public. Il a été retiré. Un `flutter run` sans
`--dart-define=API_BASE_URL=…` vise l'émulateur grâce à une constante compilée
dans `env.dart` ; un `flutter build` sans rien vise la production.
`test/core/configuration_embarquee_test.dart` empêche le fichier de revenir.

| Variable | Rôle | Sans elle |
|---|---|---|
| `ENVIRONNEMENT` | `prod` ou `dev` | `dev` : pas de contrôle de cohérence, pas d'épinglage |
| `API_BASE_URL` | adresse de l'API | la production, en dur par défaut |
| `GOOGLE_SERVER_CLIENT_ID` | client OAuth « Application Web » — *sans objet aujourd'hui, voir plus bas* | bouton Google masqué sur Android |
| `GOOGLE_IOS_CLIENT_ID` | client OAuth iOS — *idem* | bouton Google masqué sur iOS |
| `URL_CONFIG_APP` | version minimale exigée, maintenance | contrôle de mise à jour inactif |
| `EMPREINTES_CERTIFICAT` | épinglage TLS (`sha256/…`) | validation système seule |

`ENVIRONNEMENT=prod` ne fait pas que changer une étiquette : il active
`Env.verifier()`, qui refuse de démarrer si l'adresse de l'API est en HTTP
simple ou pointe sur une adresse locale. C'est le garde-fou contre la version
publiée qui appelle le poste du développeur.

---

## Construire la version Android pour Google Play

```bash
flutter pub get
flutter analyze lib test
flutter test
outils/construire-release.sh aab
```

Ne tapez plus la commande `flutter build` à la main. Celle qui figurait ici
était correcte, et l'App Bundle du build 12 a tout de même été produit **sans
`--obfuscate`** : 284 chemins source `package:saambiz/...` étaient lisibles
dans le binaire livré, avec les noms de classes et de méthodes. Un drapeau
oublié ne produit aucune erreur — juste un paquet qui s'installe et fonctionne
normalement. Le script porte les drapeaux, archive les symboles, puis **ouvre
le paquet produit et vérifie ce qu'il contient** ; il échoue si le code Dart
n'est pas obfusqué.

Variables d'environnement reconnues par le script, toutes facultatives :
`SAAMBIZ_API_BASE_URL` (défaut : la production), `SAAMBIZ_EMPREINTES_CERTIFICAT`,
`SAAMBIZ_URL_CONFIG_APP`, `SAAMBIZ_GOOGLE_IOS_CLIENT_ID`,
`SAAMBIZ_GOOGLE_SERVER_CLIENT_ID`, `SAAMBIZ_SYMBOLES` (où archiver les
symboles). Pas de `GOOGLE_SERVER_CLIENT_ID` aujourd'hui : les boutons de
connexion sociale ne sont plus affichés (voir « Connexion Google et Apple —
débranchée »).

Le résultat : `build/app/outputs/bundle/release/app-release.aab`.

Pas de `flutter clean` avant un build de publication : il effaçait les dossiers
`build/symboles-android*`, donc les symboles des versions déjà publiées.

### Inspecter un paquet déjà construit

```bash
outils/verifier-paquet.sh build/app/outputs/bundle/release/app-release.aab
```

Le script dézippe le paquet et regarde : obfuscation du code Dart (et
contre-épreuve sur des noms de classes), `.so` strippées, motifs de clés et de
jetons dans les binaires et les assets, fichiers `.env` embarqués, adresses
locales compilées, `debuggable` / `allowBackup` / `usesCleartextTraffic` dans
le manifeste **fusionné**, survie de l'icône de notification à
`shrinkResources`. Il ne lit aucun fichier de configuration : une
configuration dit ce qu'elle veut produire, le paquet dit ce qui part.

### Où sont les symboles de désobfuscation

`~/SaamBiz-symboles/<cible>/<version>_<horodatage>_<commit>/`, **hors du
dépôt** et hors de `build/`. Chaque dossier contient un `MANIFESTE.txt` :
version, commit, date, empreinte SHA-256 du paquet produit.

Un jeu de symboles ne vaut que pour **le build exact** qui l'a produit — deux
constructions de la même version donnent des symboles différents. D'où
l'horodatage dans le nom et l'empreinte dans le manifeste : c'est ce qui
permet, six mois plus tard, de relier une trace remontée par Crashlytics au
bon jeu. Sauvegardez ce dossier comme vous sauvegardez la clé de signature :
sans lui, les plantages d'une version publiée sont définitivement illisibles.

### Relire un plantage obfusqué

`app_logger.dart` envoie les erreurs Dart à Crashlytics. Avec l'obfuscation,
la pile d'appels arrive illisible dans la console, et **Crashlytics ne sait pas
la traduire** : il connaît le mapping R8 (code Java/Kotlin), pas les symboles
Dart. La traduction se fait ici :

```bash
outils/relire-plantage.sh /tmp/trace-copiee-depuis-la-console.txt 1.0.0+12
```

Sans argument, le script liste les jeux de symboles archivés. S'il en trouve
plusieurs pour la même version, il refuse de choisir et affiche les empreintes
— un mauvais jeu produit une pile plausible et fausse.

Côté Android, le mapping R8 est pris en charge automatiquement : la tâche
`injectCrashlyticsMappingFileIdRelease` s'exécute à chaque build release et
l'identifiant du mapping est injecté dans le paquet (vérifié). **Reste à faire
à la main, dans la console Firebase :** confirmer que le mapping a bien été
reçu pour la version téléversée (Crashlytics → Paramètres → déobfuscation).
Les symboles natifs (`.so`) ne sont pas déposés : `nativeSymbolUploadEnabled`
n'est pas activé, car pour une application Flutter les plantages utiles sont
des erreurs Dart, que seuls les fichiers `.symbols` ci-dessus traduisent.

### Ce que l'obfuscation fait, et ne fait pas

Elle remplace les noms et supprime les chemins source : l'analyse passe de
quelques minutes à plusieurs heures. Elle ne rend **pas** le code
indécompilable, et elle ne protège **aucun** secret — une clé compilée dans le
binaire reste une suite d'octets qu'on extrait. Tout secret doit vivre côté
serveur, pas être mieux caché.

Un `.aab` et non un `.apk` : Google Play n'accepte plus que l'App Bundle pour
une nouvelle application. Pour essayer sur un téléphone branché en USB,
`flutter build apk --release` avec les mêmes options, ou `flutter install`.

### Vérifier la signature avant de téléverser

```bash
jarsigner -verify -verbose:summary build/app/outputs/bundle/release/app-release.aab
```

Et le contenu du certificat — l'alias doit être le vôtre, pas `androiddebugkey` :

```bash
keytool -printcert -jarfile build/app/outputs/bundle/release/app-release.aab
```

Un `.aab` signé avec la clé de débogage se construit sans erreur et n'est
refusé qu'au téléversement, après le temps d'envoi. Gradle affiche désormais un
encadré d'avertissement quand `android/key.properties` manque.

---

## La clé de signature

Elle n'est pas dans le dépôt, et ne doit jamais y entrer : qui la possède peut
fabriquer une mise à jour que les téléphones accepteront comme la vôtre.
`android/.gitignore` écarte `key.properties`, `*.jks` et `*.keystore`, et un
test le vérifie (`test/android/config_release_test.dart`).

La procédure est dans `android/key.properties.example`. En résumé :

```bash
keytool -genkey -v -keystore ~/cles-android/saambiz-upload.jks \
  -keyalg RSA -keysize 2048 -validity 10000 -alias upload
cp android/key.properties.example android/key.properties   # puis remplir
```

**Sauvegardez le `.jks` et ses mots de passe ailleurs que sur ce Mac.** Avec
Play App Signing (activé par défaut pour toute nouvelle application), cette clé
n'est que la clé de *téléversement* : Google garde la vraie clé de signature et
peut vous réinitialiser l'autre en cas de perte. Sans Play App Signing, la
perdre interdit toute mise à jour — il faut republier sous un autre
`applicationId`, et les utilisateurs installés ne suivent pas.

---

## Notifications push

`firebase_core` + `firebase_messaging` pour l'acheminement,
`flutter_local_notifications` pour l'affichage quand l'application est ouverte.
Le canal Android `saambiz_push_channel` est nommé en trois endroits — le
manifeste, `lib/core/services/fcm_service.dart` et `push.service.js` côté
serveur ; un test vérifie que les deux premiers concordent.

Les deux fichiers de configuration Firebase **ne sont pas dans le dépôt** :

| Plateforme | Fichier | Emplacement |
|---|---|---|
| Android | `google-services.json` | `android/app/` |
| iOS | `GoogleService-Info.plist` | `ios/Runner/` |

Tant qu'ils manquent, l'application se construit et tourne normalement : le
plugin Gradle n'est appliqué que si le fichier existe, et
`initialiserFirebase()` encaisse l'échec. Simplement, aucune notification
n'arrive.

Les télécharger : [console Firebase](https://console.firebase.google.com) →
projet SaamBiz → ⚙️ Paramètres du projet → section *Vos applications* →
l'application Android `com.saambiz.app` → *google-services.json*.

---

## Connexion Google et Apple — débranchée

**Il n'y a rien à configurer aujourd'hui.** Les boutons « Continuer avec
Google » et « Continuer avec Apple » ne sont plus affichés : le commit
`3a4cfd2` (10/11/2026) a retiré `BoutonsConnexionSociale` de
`login_page.dart`, et aucune autre page ne l'utilise. Rien n'émet donc
`ConnexionSocialeDemandee`.

Tout le reste de la chaîne est encore là et fonctionne : le widget, le
datasource (`ConnexionSocialeSource`), l'événement du bloc, la route
`/auth/social` côté API. **Dormant, pas supprimé.**

Pour le rebrancher, il suffit de remettre le widget dans `login_page.dart`.
Il faut alors, et alors seulement :

1. **`GOOGLE_SERVER_CLIENT_ID`** à la compilation (client OAuth « Application
   Web ») pour Android, **`GOOGLE_IOS_CLIENT_ID`** pour iOS. Sans eux le bouton
   reste masqué — `ConnexionSocialeSource.googleDisponible` le vérifie, pour ne
   pas proposer une connexion qui ne peut pas aboutir.
2. **L'empreinte SHA-1** du certificat de signature, déclarée comme client
   OAuth Android pour le paquet `com.saambiz.app` — dans **le projet Google
   Cloud `402258191800`**, celui qui porte déjà le client iOS, et **non** dans
   le projet Firebase (`994725734865`) qui ne sert qu'aux notifications. Ce
   sont deux projets distincts, et c'est le piège.

   ```bash
   keytool -list -v -keystore ~/cles-android/saambiz-upload.jks -alias upload
   ```

   Il y en a **deux à déclarer** : celle de votre clé de téléversement, et
   celle de la clé que Google utilise pour signer ce qu'il distribue (Play
   Console → Configuration → Intégrité de l'application). Avec la première
   seule, la connexion marche depuis votre `.aab` local et échoue pour tout
   utilisateur venu du Play Store.

La connexion Apple n'est de toute façon proposée que sur iPhone : sur Android
elle passerait par un détour web qui n'est pas mis en place
(`ConnexionSocialeSource.appleDisponible`). Conséquence utile tant que les deux
boutons restent débranchés : la règle 4.8 de l'App Store, qui impose « Se
connecter avec Apple » dès qu'une connexion tierce est proposée, ne s'applique
pas.

---

## Ce que la version Android déclare

Lisible dans `android/app/src/main/AndroidManifest.xml`, et figé par
`test/android/config_release_test.dart` :

| | |
|---|---|
| `applicationId` / `namespace` | `com.saambiz.app` |
| `minSdk` | 24 (Android 7.0) |
| `targetSdk` / `compileSdk` | 36 |
| Trafic en clair | refusé (réautorisé pour les seuls builds debug) |
| Sauvegarde système | désactivée — nuage **et** transfert vers un téléphone neuf |
| R8 | réduction + obfuscation + `shrinkResources` |

Nous en déclarons **quatre** : `INTERNET`, `POST_NOTIFICATIONS`,
`ACCESS_COARSE_LOCATION` et `ACCESS_FINE_LOCATION`. Les deux dernières servent
aux boutiques proches, et un refus n'empêche rien. Il n'y a **pas** de
permission caméra : `image_picker` passe par l'application appareil photo du
système, qui n'en demande pas.

Mais le paquet final en porte **neuf** : les plugins ajoutent les leurs à la
fusion, et c'est le manifeste fusionné qui compte pour Google Play. Les voir
pour de vrai, après un build :

```bash
grep -oE 'android:name="android\.permission\.[A-Z_]+"' \
  build/app/intermediates/merged_manifest/release/*/AndroidManifest.xml | sort -u
```

| Ajoutée par | Permissions |
|---|---|
| `firebase_messaging` | `WAKE_LOCK`, `ACCESS_NETWORK_STATE`, `c2dm.permission.RECEIVE` |
| `flutter_local_notifications` | `VIBRATE` |
| `androidx.biometric` (via `flutter_secure_storage`) | `USE_BIOMETRIC`, `USE_FINGERPRINT` |

Aucune n'est sensible au sens de Google Play : elles ne déclenchent pas de
demande d'autorisation et n'appellent aucune justification. `USE_FINGERPRINT`
est dépréciée et ne vient que de la compatibilité d'`androidx.biometric` avec
les anciennes versions. Le rapport qui dit d'où vient chaque ligne est écrit à
chaque build dans
`build/app/intermediates/manifest_merge_blame_file/release/`.

Le bloc `<queries>` déclare les liens `https` parce que depuis Android 11 une
application ne voit plus les autres : sans cette ligne, `canLaunchUrl`
répondait toujours faux et « Contacter sur WhatsApp » prétendait que WhatsApp
n'était pas installé.

---

## Ce que le système ne doit pas garder

Android et iOS recopient ou photographient les données des applications pour
leur propre confort — sauvegarde, migration vers un téléphone neuf, vignette
du sélecteur d'applications. Deux endroits où cela touchait des données que
l'utilisateur n'a pas choisi d'exposer.

### Sauvegarde et transfert vers un téléphone neuf

`android:allowBackup="false"` ne couvre **que** la sauvegarde dans le nuage.
Depuis Android 12 (API 31), le transfert d'appareil à appareil se règle
uniquement par `android:dataExtractionRules`, et **sans la section
`<device-transfer>` la totalité des données de l'application suit sur le
nouveau téléphone** — y compris `shared_prefs/FlutterSecureStorage.xml`, donc
`jwt_token`, `refresh_token`, `user_id` et `comptes_memorises` (les jetons de
rafraîchissement de jusqu'à cinq comptes mémorisés).

`android/app/src/main/res/xml/data_extraction_rules.xml` exclut ce fichier des
deux sections. L'exclusion porte sur le **nom de fichier**, pas sur tout le
domaine `sharedpref` : `FlutterSharedPreferences.xml` contient le panier, les
favoris et le marqueur d'accueil, que l'utilisateur a tout intérêt à
retrouver.

La gravité, sans la gonfler : la clé maîtresse d'`EncryptedSharedPreferences`
vit dans le Keystore matériel et n'est pas exportable, donc un fichier recopié
est en principe indéchiffrable sur l'appareil d'arrivée. C'est de la défense
en profondeur, pas une fuite ouverte — mais ce fichier n'a aucune raison de
voyager.

Le nom `FlutterSecureStorage` vient de `SHARED_PREFERENCES_NAME` dans
`flutter_secure_storage` (version verrouillée : 9.2.4). Il est redéfinissable
par `AndroidOptions(sharedPreferencesName:)` : **si quelqu'un le redéfinit un
jour, l'exclusion ci-dessus ne protège plus rien** et il faut mettre le
fichier de règles à jour. Aujourd'hui `lib/injection_container.dart` ne passe
que `encryptedSharedPreferences`, donc le nom par défaut s'applique.

**NON TESTÉ** : le transfert lui-même. Il demande deux appareils physiques et
une vraie mise en route de téléphone neuf.

### Capture système de l'écran de certification

L'écran de certification vendeur affiche le recto et le verso d'une pièce
d'identité. Quand l'application passe en arrière-plan, le système photographie
l'écran pour la vignette du sélecteur d'applications et range l'image **en
clair** dans le conteneur de l'application.

`ProtectionEcran` (`lib/core/services/protection_ecran.dart`) expose
`activer()` et `desactiver()` à travers le canal `saambiz/protection_ecran` ;
`certification_page.dart` les appelle dans `initState` et `dispose`. **Cela ne
concerne que cet écran** : le catalogue, le panier et la messagerie n'ont
aucune raison de refuser les captures, et un vendeur a de bonnes raisons d'en
prendre.

Les deux plateformes ne protègent pas la même chose :

| | Android (`MainActivity.kt`) | iOS (`AppDelegate.swift`) |
|---|---|---|
| Mécanisme | `FLAG_SECURE` posé et retiré sur la **fenêtre** | vue opaque posée sur la fenêtre de la scène |
| Vignette du sélecteur | refusée | masquée |
| Capture d'écran de l'utilisateur | refusée | **possible — iOS ne permet pas de l'empêcher** |

Deux pièges rencontrés, écrits ici pour qu'ils ne se reprennent pas :

- `FLAG_SECURE` est un drapeau de **fenêtre**, pas d'application. Le poser une
  fois au démarrage rendrait toute l'application incapturable.
- Côté iOS, la recette habituelle — masquer dans
  `applicationWillResignActive` — **n'aurait rien fait ici**. `Info.plist`
  déclare un manifeste de scènes (`UISceneDelegateClassName =
  FlutterSceneDelegate`), et dans une application à scènes UIKit remet le
  cycle de vie au délégué de **scène** sans plus appeler cette méthode sur
  l'`AppDelegate`. Le masque est donc posé sur les notifications
  `UIScene.willDeactivate` et `UIApplication.willResignActive`, ce qui couvre
  les deux cycles de vie.

Un nom de méthode inconnu remonte en erreur des deux côtés
(`notImplemented` / `FlutterMethodNotImplemented`), exprès : un appel mal
orthographié ne doit pas passer pour un succès et laisser l'écran nu. Côté
Dart l'appel est enveloppé et ne lève jamais — la protection est un
supplément, pas une condition d'affichage.

**NON TESTÉ** : la capture elle-même. Il faut mettre l'application en
arrière-plan sur un appareil et aller lire `Library/Caches/Snapshots`.

### Pourquoi il n'y a pas de `network_security_config`

C'est une décision, pas un oubli, et elle est écrite dans le manifeste.
`minSdk` vaut 24 : depuis Android 7 les autorités ajoutées par l'utilisateur
ne sont déjà pas approuvées, donc un `<trust-anchors>` « système seulement »
ne réécrirait que le défaut, et `cleartextTrafficPermitted="false"` que
l'attribut déjà présent. La seule chose qu'un tel fichier ajouterait vraiment
est `<pin-set>`, et l'épinglage a été écarté sur la chaîne réelle (voir
`lib/core/config/env.dart`).

Surtout, il a un coût : un `networkSecurityConfig` **supplante**
`usesCleartextTraffic`. La réautorisation du trafic en clair pour
`http://10.0.2.2` dans `src/debug/AndroidManifest.xml` cesserait d'avoir
effet, et il faudrait un second fichier sous `src/debug/res/xml/` pour garder
l'émulateur utilisable. Un test échoue si un `networkSecurityConfig` apparaît,
en disant quoi y porter.

---

## Développement

```bash
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:5000/saambiz/v1
```

`10.0.2.2` est l'alias de la machine hôte vu depuis l'émulateur Android. Sur un
téléphone physique, mettez l'adresse IP du poste. Le manifeste de debug
réautorise le trafic en clair pour ce cas précis, et pour lui seul.

```bash
flutter test                      # 192 tests
flutter analyze lib test
```

## Documents

- `PRIVACY_POLICY.md` — politique de confidentialité. **À publier sur une page
  web accessible** et à renseigner dans Play Console et l'App Store ; elle
  comporte encore des `[À COMPLÉTER]` (raison sociale, date, e-mail).

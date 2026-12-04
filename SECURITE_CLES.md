# Clés et secrets de SaamBiz Mobile

Audit du 28/11/2026, sur `main` à 3bfafb9. Portée : tous les fichiers suivis par
git, tous les fichiers du disque, l'historique complet de toutes les branches, et
les paquets réellement publiés — `app-release.aab` et `saambiz.ipa` dézippés puis
passés au `strings`.

Ce document n'est pas un avis général sur la sécurité. C'est la liste des gestes
qui restent à faire, dans l'ordre, avec à chaque fois **ce qui casse si on s'y
prend mal**. Les quatre premiers sont à faire par une personne, dans une console
web : aucun ne se fait dans ce dépôt.

---

## 1. À révoquer et renouveler : rien

Aucune clé n'est à révoquer. Ce n'est pas une absence de recherche, c'est un
résultat : la seule chose qui ressemble à un secret dans ce projet, le mot de
passe du keystore, n'est ni dans le dépôt, ni dans l'historique, ni dans les
paquets publiés (vérifié par recherche directe : zéro occurrence dans les trois).

Révoquer une clé a un coût, et le coût n'est pas le même selon la clé. Voici donc
le verdict pour chacune de celles qu'un tiers peut lire aujourd'hui, avec ce
qu'il pourrait concrètement en faire.

| Clé | Lisible par un tiers ? | À révoquer ? | Ce qu'un tiers peut en faire aujourd'hui |
|---|---|---|---|
| Clé d'API Firebase **Android**<br>`AIzaSyCGe26xrNHuF040rRKSG_4ihU2i-Wgo0yQ`<br><sub>`android/app/google-services.json`</sub> | **Oui**, extraite de l'AAB au `strings` | **Non** | Appeler les API Google activées sur `saambiz-ca926` qui acceptent cette clé : enregistrer de faux jetons d'appareil, gonfler les compteurs d'installation, consommer du quota. **Il ne peut lire ni écrire aucune donnée** — l'application n'embarque ni Firestore, ni Storage, ni Firebase Auth. |
| Clé d'API Firebase **iOS**<br>`AIzaSyDRSRAkt4bCFuqzd-B5BJ1XsFfn1N8oXnI`<br><sub>`ios/Runner/GoogleService-Info.plist`</sub> | **Oui**, embarquée dans l'IPA | **Non** | Identique à la précédente. |
| Identifiant OAuth iOS<br>`com.googleusercontent.apps.402258191800-…`<br><sub>`ios/Flutter/Google.xcconfig`</sub> | **Oui**, c'est un schéma d'URL de l'`Info.plist` | **Non** | Rien. Un client OAuth natif n'a pas de secret associé : l'identifiant est public par construction, et le serveur Google vérifie l'application, pas le secret. |
| Identité d'équipe Apple<br>`DR54MH4Z4J` — Balla BEYE | **Oui**, dans le profil de provisionnement de tout IPA signé | **Non** | Rien. C'est une information publique de toute application de l'App Store. |
| Mot de passe du keystore de téléversement<br><sub>`android/key.properties`, non versionné</sub> | **Non** | **À décider** — voir §3 | Rien à distance. Il faut déjà avoir accès à ce Mac, et au fichier `.jks` qui vit hors du dépôt. |
| Identifiants marchands Wave / Orange Money | — | **Sans objet** | Ils n'existent pas encore. `lib/core/paiement/paiement_simule.dart` est une simulation locale, sans aucun appel réseau. Voir §6. |

**Pourquoi « non » sur les clés Firebase, alors qu'elles sont bel et bien
lisibles.** Ce sont des identifiants de client, pas des secrets : leur rôle est
de dire à Google « cette requête vient de l'application SaamBiz ». Elles doivent
être dans le paquet pour que l'application fonctionne. Les faire tourner n'y
changerait rien — la nouvelle clé serait tout aussi lisible dès la première
version publiée. Et cela coûterait cher : **toutes les installations existantes
cesseraient de recevoir les notifications jusqu'à ce que chaque utilisateur mette
l'application à jour**, ce qui prend des semaines sur un parc réel, voire jamais
pour ceux qui ne mettent pas à jour.

Ce qui protège réellement une clé de client, ce n'est pas son secret, c'est sa
**portée** : à quelles applications elle est réservée, et à quelles API elle
donne accès. C'est le §2, et c'est la seule action vraiment utile de ce document.

---

## 2. Restreindre les deux clés Firebase

**Pourquoi.** Une clé Firebase non restreinte est utilisable par n'importe qui,
depuis n'importe où, sur toutes les API activées du projet. Restreinte, elle ne
vaut plus rien hors de l'application SaamBiz. C'est la différence entre « clé
publique » et « clé publique inoffensive ».

**Rassurance avant de commencer.** Une restriction se retire en dix secondes dans
la même page. Rien n'est détruit, aucune clé n'est renouvelée, aucune mise à jour
de l'application n'est nécessaire. Si quelque chose casse, on retire la
restriction et tout revient. L'expérience est donc bon marché — contrairement à
une rotation, qui elle est irréversible côté utilisateurs.

### 2.1 — D'abord, réunir les deux empreintes Android

Il en faut **deux**, et c'est le piège : celle de votre clé de téléversement, et
celle de la clé avec laquelle Google signe ce qu'il distribue. Avec la première
seule, tout marche depuis votre `.aab` local et **casse pour tout utilisateur
venu du Play Store**.

**Empreinte de la clé de téléversement** — déjà relevée, rien à faire :

```
SHA-1   : 24:59:4E:35:AE:C6:55:DC:00:99:C3:87:BC:9A:37:E1:09:E2:47:88
SHA-256 : 15:CB:B3:78:32:37:6D:78:54:4F:32:D6:B2:35:65:05:A0:0B:8F:00:33:23:C5:97:F9:07:C7:FF:13:04:C1:E1
```

(Une empreinte de certificat est une valeur publique : elle voyage dans chaque
APK signé. La noter ici ne l'expose pas.)

Pour la retrouver vous-même plus tard :

```bash
keytool -list -v -keystore ~/cles-android/saambiz-upload.jks -alias upload
```

**Empreinte de la clé de signature Play** — à aller chercher : Play Console →
SaamBiz → *Test et publication* → *Configuration* → *Intégrité de l'application*
→ onglet *Signature d'application*. Copier le SHA-1 du « certificat de signature
de l'application ».

> Si cette page annonce que Play App Signing n'est pas activé, il n'y a qu'une
> empreinte, la vôtre — et lisez le §4, qui est alors plus urgent que celui-ci.

### 2.2 — Restreindre la clé Android

1. Ouvrir <https://console.cloud.google.com>.
2. En haut, sélecteur de projet → choisir **`saambiz-ca926`**.
   Vérifier le nom : c'est le projet Firebase, et il est distinct du projet
   `402258191800` qui porte les clients OAuth.
3. Menu ☰ → **API et services** → **Identifiants**.
4. Section *Clés d'API* → cliquer sur la clé dont la valeur se termine par
   `…Wgo0yQ` (son nom est en général « Android key (auto created by Firebase) »).
5. *Restrictions relatives aux applications* → cocher **Applications Android**.
6. **Ajouter un élément**, deux fois :
   - nom du package `com.saambiz.app` + empreinte SHA-1 de la **clé de
     téléversement** (§2.1) ;
   - nom du package `com.saambiz.app` + empreinte SHA-1 de la **clé de signature
     Play** (§2.1).
7. **Enregistrer**. Ne pas toucher aux restrictions d'API pour l'instant.

### 2.3 — Restreindre la clé iOS

Même page, clé se terminant par `…8oXnI` (« iOS key (auto created by
Firebase) ») → *Restrictions relatives aux applications* → **Applications iOS**
→ ajouter l'identifiant de bundle **`com.saambiz.app`** → **Enregistrer**.

### 2.4 — Vérifier sur un vrai téléphone, avant d'aller plus loin

**À ne pas sauter.** La propagation prend quelques minutes.

Sur un appareil Android **installé depuis le Play Store** (pas un `.aab` local —
c'est précisément ce chemin-là que l'étape 2.2 peut casser) et sur un iPhone :

1. Désinstaller puis réinstaller l'application, pour forcer un nouvel
   enregistrement auprès de FCM.
2. Se connecter, et vérifier qu'une notification push arrive bien.

**Ce qui casse si les empreintes sont incomplètes :** l'enregistrement du jeton
d'appareil échoue **silencieusement**. L'application se lance et fonctionne
normalement ; seules les notifications push s'arrêtent, et seulement pour les
utilisateurs venus du Play Store. Rien dans l'interface ne le signale. C'est pour
cela que la vérification se fait sur une installation du Store et pas sur votre
build.

En cas de problème : retirer la restriction (repasser sur *Aucune*), enregistrer,
et reprendre au §2.1 avec la bonne empreinte.

### 2.5 — Seulement ensuite, restreindre les API

Une fois les push confirmées, revenir sur chacune des deux clés →
*Restrictions relatives aux API* → **Restreindre la clé** → ne laisser cochées
que :

- **Firebase Installations API**
- **FCM Registration API**

Enregistrer, puis **refaire la vérification du §2.4**, et regarder en plus si les
plantages continuent d'arriver dans la console Crashlytics (compter jusqu'à
24 h : Crashlytics n'est pas temps réel).

**Ce qui casse si la liste est trop étroite :** mêmes symptômes silencieux qu'en
2.4, auxquels s'ajoute l'arrêt des remontées Crashlytics. Si c'est le cas,
ajouter **Firebase Crashlytics API** à la liste. Je n'ai pas pu vérifier depuis
le dépôt quelles API exactes sont sollicitées à l'exécution : l'application
n'embarque que `firebase_core`, `firebase_messaging` et `firebase_crashlytics`,
mais la liste finale se constate sur l'appareil. Procéder par ajout, pas par
suppression.

---

## 3. Mot de passe du keystore de téléversement — une décision à prendre

Le fichier `android/key.properties` contient les deux mots de passe en clair.
C'est inévitable : Gradle les lit sous cette forme, il n'y a pas d'autre
possibilité dans ce flux. Ce fichier n'est **pas** versionné, et il ne l'a jamais
été sur aucune branche.

Deux choses ont été faites le 28/11 : les droits de `android/key.properties` et de
`~/cles-android/saambiz-upload.jks` sont passés de `644` à `600`. macOS les avait
créés lisibles par tout compte de cette machine.

**Ce qui reste, et que vous seul pouvez trancher :** le mot de passe choisi
ressemble à un mot de passe personnel, du genre qui sert aussi ailleurs. S'il
sert — ou a servi — à une messagerie, à la Play Console, au compte Apple ou à
quoi que ce soit d'autre, alors le vrai risque n'est pas le keystore : c'est que
ce fichier texte, qui part dans les sauvegardes et passe à l'écran lors d'un
partage d'écran, donne accès à tout le reste.

**Si c'est le cas, le changer — et c'est gratuit :**

```bash
keytool -storepasswd -keystore ~/cles-android/saambiz-upload.jks
```

```bash
keytool -keypasswd -keystore ~/cles-android/saambiz-upload.jks -alias upload
```

Puis reporter les deux nouvelles valeurs dans `android/key.properties`.

**Ce qui casse : rien.** C'est le point important, et c'est la raison de ne pas
hésiter. Changer le mot de passe ne touche pas au certificat : la clé privée est
la même, les empreintes SHA-1 et SHA-256 du §2.1 ne bougent pas, Google Play
continue d'accepter les mises à jour, et les empreintes déclarées comme clients
OAuth restent valables. Ce qui est irremplaçable dans cette affaire, c'est le
fichier `.jks` lui-même, pas le mot de passe qui le protège.

---

## 4. Play App Signing — à vérifier

Play Console → SaamBiz → *Test et publication* → *Configuration* →
*Intégrité de l'application*.

**S'il est actif** (le cas normal pour une application publiée récemment) :
`~/cles-android/saambiz-upload.jks` n'est qu'une clé de téléversement. La perdre
est ennuyeux mais réparable — Google peut en autoriser une nouvelle.

**S'il ne l'est pas** : ce fichier `.jks` est la seule et unique clé de
l'application. La perdre signifie **ne plus jamais pouvoir mettre SaamBiz à
jour** : il faudrait republier sous un autre identifiant de package, et les
utilisateurs déjà installés ne suivraient pas. Dans ce cas, avant toute autre
chose : une copie du `.jks` sur un support chiffré hors de ce Mac, et les deux
mots de passe dans un gestionnaire de mots de passe.

---

## 5. La clé APNs à venir — le seul vrai secret de ce projet

Les notifications push iOS demandent une clé d'authentification APNs, à créer
sur <https://developer.apple.com> → *Certificates, Identifiers & Profiles* →
*Keys*, puis à téléverser dans la console Firebase → *Cloud Messaging*.

Celle-là, contrairement à tout le reste de ce document, **est un secret serveur**.
Elle autorise l'envoi de notifications à tous les appareils, pour toutes les
applications de l'équipe Apple `DR54MH4Z4J`.

Trois choses à savoir avant de cliquer sur *Download* :

1. Apple ne la redonne jamais. Le fichier `AuthKey_XXXXXXXXXX.p8` ne se
   télécharge **qu'une fois**.
2. Il arrive dans `~/Downloads`. Il n'a rien à faire dans ce dépôt. Sa place est
   un gestionnaire de mots de passe ou un disque chiffré, et la console Firebase.
3. `.gitignore` ne couvre pas encore `*.p8` — voir §7. Posé dans `ios/` avant que
   ces lignes n'y soient, il serait committé au prochain `git add`.

**Si elle fuite un jour**, là il faut révoquer, et c'est peu coûteux : Apple
Developer → *Keys* → révoquer la clé, en créer une autre, la téléverser dans
Firebase. Ce qui casse : les notifications iOS, le temps que la nouvelle clé soit
en place — quelques minutes. **Aucune mise à jour de l'application n'est
nécessaire**, la clé vit côté serveur. C'est tout l'écart avec une clé embarquée
dans le paquet, qui elle ne peut pas être changée sans attendre que chaque
utilisateur mette à jour.

---

## 6. Wave et Orange Money, quand les API seront branchées

Aujourd'hui : rien à protéger. `lib/core/paiement/paiement_simule.dart` est une
simulation purement locale — trois numéros de test, aucun appel réseau, aucun
identifiant marchand nulle part dans l'application.

Le jour où les API des opérateurs sont branchées, la règle tient en une phrase :
**les clés marchandes restent dans `Saambiz_Back`**. L'application appelle
`/commandes/:id/payer`, et c'est le serveur qui parle à Wave et à Orange Money.

Et surtout, le piège à ne pas tomber dedans : `--dart-define` **n'est pas une
protection**. Une valeur passée ainsi est compilée dans le binaire, et un
`strings` sur la bibliothèque suffit à la relire. C'est exactement ainsi que la
clé Firebase Android a été retrouvée dans l'AAB au cours de cet audit. Une clé
marchande passée par `--dart-define` est une clé marchande publiée.

---

## 7. `.gitignore` — fait le 04/12/2026

Ces six motifs n'étaient pas couverts, et étaient donc committables par
accident. Ils sont désormais dans `.gitignore`, section « Secrets » :

```gitignore
.env.*
!.env.example
*.p8
*.p12
*.pem
*.cer
*.mobileprovision
```

Vérifié, et pas seulement au `git check-ignore` : un vrai fichier
`ios/AuthKey_TEST000000.p8` déposé dans l'arborescence n'apparaît plus dans
`git status`, et `git add` le refuse explicitement. Aucun fichier déjà suivi
n'est devenu ignoré. L'exception `!.env.example` reste comme porte ouverte à un
futur modèle sans valeurs, et doit rester **après** le motif `.env.*` pour le
reprendre — le `.env.example` d'origine a été supprimé en même temps que le
mécanisme qu'il documentait (§8).

**Vous n'avez donc plus rien à faire ici avant le §5.** Rien n'a été retiré du
dépôt : `.gitignore` ne protège que ce qui n'y est pas encore entré. Si un jour
un fichier de ce genre s'y trouve malgré tout, le retirer de l'index ne suffira
pas — il resterait lisible dans l'historique, et la bonne réponse serait alors de
le **révoquer** auprès du service qui l'a émis, pas de réécrire l'historique.

---

## 8. `.env` ne part plus dans le paquet — fait le 04/12/2026

Aucun geste de votre part ici, c'est réglé dans le code.

**Le constat.** `pubspec.yaml` déclarait `.env` comme asset : le fichier partait
tel quel dans l'application, et un `unzip` suffisait à le lire. Constaté, pas
supposé — il était dans `app-release.aab` sous
`base/assets/flutter_assets/.env`, et dans `saambiz.ipa` sous
`Payload/Runner.app/…/flutter_assets/.env`, avec son contenu en clair.

Il n'y avait **aucun secret dedans**, et la version publiée ignorait de toute
façon son adresse. L'ennui était ailleurs, en deux points. D'abord, un fichier
nommé `.env` à la racine d'un projet finit toujours par recevoir une clé, posée
là par quelqu'un qui croira qu'elle est protégée — alors qu'elle serait publiée
en clair chez chaque utilisateur. Ensuite, la garde qui ignorait le `.env` en
release portait sur l'adresse de l'API et **pas** sur `AUTH_LOGIN_PATH` : le
chemin de la route de connexion d'une application en magasin venait donc
réellement du fichier embarqué.

**Ce qui a été fait.** Le fichier est sorti des assets, et les trois lectures
qui l'y retenaient ont disparu avec lui : la route de connexion est revenue dans
`AuthEndpoints`, `_validateEnvVariables()` — qui exigeait trois clés du `.env` et
**levait** si l'une manquait, y compris en release — est supprimée, et les
coordonnées du service client sont des constantes. Le repli des postes de
développement, qui vivait dans ce fichier, est maintenant une constante compilée
dans `env.dart` : un `flutter run` sans `--dart-define` vise toujours
l'émulateur, et non la production.

**Vérifié.** `.env` a disparu du paquet d'assets reconstruit et de son manifeste.
`test/core/configuration_embarquee_test.dart` échoue si le fichier revient dans
`pubspec.yaml` ou si `flutter_dotenv` est réimporté dans `lib/` — les deux cas
ont été provoqués pour s'en assurer. 584 tests passent, zéro erreur d'analyse.

Votre `.env` local existe encore sur le disque. Il est désormais **inerte** :
plus rien ne le lit. Vous pouvez le supprimer.

---

## Annexe — ce qui a été vérifié et qui est propre

Pour ne pas y revenir, et pour que ce document ne soit pas relu comme une liste
de problèmes alors qu'il est surtout une liste de gestes de confort.

- **Historique git** : les deux seules valeurs `AIzaSy…` de tout l'historique
  sont les deux clés actuelles. Aucun jeton réel (le `eyJhbGciOi…` trouvé est une
  valeur de test de `journal_sensible_test.dart`). `storePassword` et
  `keyPassword` n'apparaissent qu'avec des valeurs de remplissage. `.env`,
  `android/key.properties` et `*.jks` n'ont jamais été versionnés, sur aucune
  branche. **Rien à effacer, et de toute façon on n'efface pas :** un secret
  présent dans un historique se révoque, il ne se réécrit pas — réécrire
  l'historique d'un dépôt déjà déployé casse le travail en cours sans retirer le
  secret des copies déjà clonées.
- **Stockage des jetons** : `FlutterSecureStorage` partout — Keychain sur iOS,
  `EncryptedSharedPreferences` sur Android. `SharedPreferences` ne porte que
  panier, favoris, onboarding, centres d'intérêt, identifiant visiteur et
  localisation : rien de sensible.
- **Journaux** : `journal_sensible.dart` masque mots de passe, jetons et en-têtes
  d'autorisation, et il est branché sur l'intercepteur HTTP. Les traces de mise
  au point se taisent en version publiée.
- **Configuration** : `lib/core/config/env.dart` ne contient aucune valeur
  sensible en dur, et refuse le démarrage d'une version de production qui
  viserait une adresse en HTTP simple ou une adresse de développement.
- **Clés et certificats** : aucune copie de keystore, de `.p12`, de `.p8` ou de
  clé privée dans le dépôt.

# Règles R8 / ProGuard — SaamBiz
#
# Le code métier de SaamBiz est en Dart, compilé en code machine ARM dans
# libapp.so : R8 ne le voit pas et ne le protège pas. C'est `--obfuscate` qui
# s'en charge (voir outils/construire-release.sh). Les règles ci-dessous ne
# concernent que la couche Android/Kotlin et les plugins natifs.
#
# RÈGLE DE TENUE DE CE FICHIER : chaque `-keep` nomme le plugin qui l'impose et
# la raison technique. Une règle sans justification vérifiée est une règle à
# supprimer — mais la supprimer sans vérifier casse en Release des fonctions
# qui marchent en Debug, et cela ne se voit que chez l'utilisateur.
#
# Ce que R8 fait déjà sans qu'on l'écrive ici, et qu'il est donc inutile de
# répéter :
#   — `proguard-android-optimize.txt` (AGP) couvre Parcelable.CREATOR, les
#     enum, les méthodes natives, les constructeurs de View ;
#   — le SDK Flutter ajoute flutter_proguard_rules.pro, qui conserve les
#     implémentations de FlutterPlugin ;
#   — les AAR apportent leurs propres règles : firebase-common,
#     firebase-crashlytics en ont ; GSON 2.12.0 (tiré par
#     flutter_local_notifications 20.1.0) embarque META-INF/proguard/gson.pro,
#     qui conserve les sous-classes de TypeToken. Inutile d'ajouter ici un
#     `-keep class com.dexterous.** { *; }` : la chaîne GSON du plugin ne sert
#     qu'aux notifications PLANIFIÉES, et SaamBiz n'appelle que `show()`.

# ─── Moteur et embedding Flutter ─────────────────────────────────────────────
#
# libflutter.so appelle les classes de l'embedding par JNI, c'est-à-dire par
# leur nom : R8 ne voit aucun appelant côté Java et les supprimerait.
# Une seule règle suffit — les cinq lignes `io.flutter.app.**`,
# `io.flutter.plugin.**`, `io.flutter.util.**`, `io.flutter.view.**` et
# `io.flutter.plugins.**` qui figuraient ici étaient toutes englobées par
# celle-ci. Laisser le moteur Flutter lisible ne révèle rien de SaamBiz : il
# est identique dans toutes les applications Flutter publiées.
#
# Ce que `seeds.txt` du build release dit de ces règles, pour qui voudra les
# resserrer un jour : aucune ne retenait du vide, mais les volumes sont très
# inégaux — io.flutter.** retient 8 096 entrées, io.flutter.plugins.** 2 973,
# io.flutter.view.** 662, io.flutter.util.** 35, et io.flutter.app.** DEUX :
# la classe `io.flutter.app.FlutterApplication` et son constructeur.
#
# Cette classe est l'ancienne API d'embedding v1. SaamBiz utilise la v2
# (`flutterEmbedding = 2` au manifeste, MainActivity dérivée de
# io.flutter.embedding.android.FlutterActivity, et `${applicationName}` résolu
# en android.app.Application). Elle est donc embarquée dans l'AAB livré —
# vérifié, `io/flutter/app/FlutterApplication` est bien dans classes.dex, et le
# mapping la montre conservée sous son nom — sans que rien ne l'appelle.
# `io.flutter.**` l'englobant, la déduplication ci-dessus n'y change rien. On
# la laisse : l'exclure (`-keep class !io.flutter.app.**,io.flutter.** { *; }`)
# économiserait une classe pour un risque non nul, échange qui n'en vaut pas
# la peine. Mais le constat est écrit, plutôt que de rester une règle que
# personne ne vérifie.
-keep class io.flutter.** { *; }
-dontwarn io.flutter.embedding.**

# ─── Google Play Core ────────────────────────────────────────────────────────
#
# R8 référence ces classes (livraison différée de modules) même quand
# l'application n'en fait pas usage. On tait l'avertissement plutôt que
# d'ajouter la dépendance play-core, inutile ici.
-dontwarn com.google.android.play.core.**

# ─── flutter_secure_storage 9.2.4 — stockage des jetons ──────────────────────
#
# Le plugin chiffre via androidx.security:security-crypto:1.1.0-alpha06 et
# com.google.crypto.tink:tink-android:1.9.0 (déclarés dans son build.gradle).
# EncryptedSharedPreferences s'appuie sur Tink, qui résout ses primitives par
# réflexion sur des noms de types. Une classe renommée ici ne casse pas la
# compilation : elle fait échouer la lecture du jeton à l'exécution, donc
# déconnecte l'utilisateur sans message.
-keep class androidx.security.crypto.** { *; }
-dontwarn androidx.security.crypto.**

# ─── Firebase — notifications push et Crashlytics ────────────────────────────
#
# CETTE RÈGLE N'EST PAS UNE PRÉCAUTION, elle est nécessaire, et le commentaire
# qu'elle portait avant (« si ajouté ultérieurement — conservation par
# précaution ») était faux : Firebase est utilisé, et voici le mécanisme exact.
#
# Firebase s'initialise par découverte de composants : ComponentDiscoveryService
# lit, dans le manifeste fusionné, des meta-data dont le NOM contient la classe
# à charger, par exemple
#   android:name="com.google.firebase.components:com.google.firebase.messaging.FirebaseMessagingRegistrar"
# puis l'instancie par réflexion. AGP conserve les classes citées dans la
# VALEUR d'un attribut de manifeste, pas celles cachées dans son nom : sans ce
# `-keep`, R8 renomme les douze registrars (vérifié dans le mapping du build
# du 24/11, où ils apparaissent inchangés uniquement grâce à cette règle),
# ComponentDiscoveryService ne les trouve plus, et Firebase ne démarre pas.
# Conséquence : plus aucune notification push et plus aucun rapport de
# plantage, sans la moindre erreur visible.
#
# La règle est volontairement large. Un `-keep class * implements
# com.google.firebase.components.ComponentRegistrar` serait plus fin, mais le
# gain est nul en pratique — le SDK Firebase n'est pas du code SaamBiz, et
# l'obfusquer ne protège rien — tandis que le risque, lui, est une panne de
# notifications invisible jusqu'au signalement d'un vendeur.
-keep class com.google.firebase.** { *; }
-dontwarn com.google.firebase.**

# ─── Kotlin / coroutines ─────────────────────────────────────────────────────
#
# Plusieurs plugins (geolocator, image_cropper, google_sign_in) sont écrits en
# Kotlin et tirent kotlinx.coroutines, qui référence des classes absentes à la
# compilation Android.
-dontwarn kotlinx.coroutines.**

# `Signature` est exigé par GSON pour résoudre les types génériques
# (TypeToken) ; `*Annotation*` couvre RuntimeVisibleAnnotations et
# AnnotationDefault, également requis par GSON ; `InnerClasses` et
# `EnclosingMethod` servent aux classes anonymes, dont les TypeToken du plugin
# de notifications.
-keepattributes Signature,InnerClasses,EnclosingMethod,*Annotation*

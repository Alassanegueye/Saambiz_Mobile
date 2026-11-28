import 'dart:io';

import 'app_logger.dart';

/// Efface une copie temporaire laissée sur l'appareil.
///
/// `ImagePicker` et `ImageCropper` ne rendent pas le fichier d'origine : ils
/// en déposent une copie dans le cache de l'application (`…/cache/` sur
/// Android, `tmp/` sur iOS) et rendent ce chemin. Rien ne l'efface — ni le
/// système, de façon fiable, ni la déconnexion, ni la suppression du compte.
/// Pour une photo de produit, c'est sans conséquence : le vendeur la publie.
/// Pour le recto et le verso d'une pièce d'identité, la copie reste lisible
/// sur un téléphone revendu, confié à un réparateur, perdu ou volé.
///
/// Ne lève jamais : un fichier déjà parti, ou un refus du système, ne doit
/// pas faire échouer l'action en cours.
Future<void> effacerCopieLocale(String? chemin) async {
  if (chemin == null || chemin.isEmpty) return;
  try {
    final fichier = File(chemin);
    if (await fichier.exists()) await fichier.delete();
  } catch (e) {
    logDebug('copie locale non effacée : $e');
  }
}

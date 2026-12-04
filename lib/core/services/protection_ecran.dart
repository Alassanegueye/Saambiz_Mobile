import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../utils/app_logger.dart';

/// Empêche le système de garder une image de l'écran affiché.
///
/// À n'activer que sur un écran qui montre une donnée qu'un tiers ne doit pas
/// pouvoir lire sur un téléphone en main. Aujourd'hui il n'y en a qu'un : la
/// certification du vendeur, qui affiche le recto et le verso de sa pièce
/// d'identité. Le reste de l'application — catalogue, panier, messagerie —
/// n'a aucune raison de refuser les captures d'écran, et un vendeur a de
/// bonnes raisons d'en prendre (envoyer sa commande au support).
///
/// LES DEUX PLATEFORMES NE PROTÈGENT PAS LA MÊME CHOSE :
///
///  * **Android** : `FLAG_SECURE` est posé sur la fenêtre. La capture d'écran
///    de l'utilisateur **et** la vignette du sélecteur d'applications sont
///    refusées par le système.
///  * **iOS** : il n'existe **aucun équivalent**. Une vue opaque masque la
///    fenêtre quand la scène se désactive, donc l'instantané que le système
///    range en clair dans `Library/Caches/Snapshots` ne montre rien. Mais la
///    **capture d'écran déclenchée par l'utilisateur reste possible**, et iOS
///    ne permet pas de l'empêcher.
///
/// Le drapeau est posé et retiré par écran, pas une fois pour l'application :
/// [activer] à l'entrée, [desactiver] à la sortie.
class ProtectionEcran {
  ProtectionEcran._();

  @visibleForTesting
  static const MethodChannel canal = MethodChannel(
    'saambiz/protection_ecran',
  );

  /// Protège l'écran courant.
  static Future<void> activer() => _appeler('activer');

  /// Rend l'écran courant à son comportement normal.
  static Future<void> desactiver() => _appeler('desactiver');

  /// Ne lève jamais.
  ///
  /// Le natif répond `notImplemented` à un nom de méthode inconnu — exprès,
  /// pour qu'un appel mal orthographié ne passe pas pour un succès et ne
  /// laisse pas l'écran nu en croyant le protéger. Une plateforme sans
  /// implémentation (web, bureau, test) remonte la même
  /// `MissingPluginException`. Dans les deux cas l'écran doit continuer de
  /// s'afficher : la protection est un supplément, pas une condition.
  static Future<void> _appeler(String methode) async {
    try {
      await canal.invokeMethod<bool>(methode);
    } catch (e) {
      logDebug("protection d'écran « $methode » indisponible : $e");
    }
  }
}

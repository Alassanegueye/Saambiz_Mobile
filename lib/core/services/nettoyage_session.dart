import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'localisation_service.dart';
import 'portee_compte.dart';

/// Ce qu'un compte laisse derrière lui quand il quitte le téléphone.
///
/// Un compte sort par quatre chemins — déconnexion volontaire, changement de
/// compte, suppression du compte, et session fermée sans lui (jeton refusé
/// par le serveur, ou longue inactivité). Ils ne faisaient pas le même
/// ménage : seul le premier effaçait quelque chose. Ils passent désormais
/// tous par ici, pour qu'ils ne redivergent pas.
///
/// Ce qui part :
///  * `user_id` — plus rien ne s'y rattache une fois la session fermée ;
///  * la **portée** des copies locales : le panier et les favoris du compte
///    restent sur l'appareil sous sa clé (il les retrouve en revenant), mais
///    cessent d'être montrés à qui prend l'écran ensuite ;
///  * la **dernière position** relevée, qui dit le domicile ou le lieu de
///    travail de la personne.
///
/// Ce qui reste, volontairement : les comptes mémorisés (l'écran de choix de
/// compte les propose, sans leur jeton), et le fait que l'autorisation de
/// localisation ait déjà été demandée.
///
/// Les jetons eux-mêmes sont effacés par `TokenService.clearToken()`, qui
/// prévient aussi l'application du changement d'état.
Future<void> nettoyerTracesDuCompte({
  required SharedPreferences prefs,
  required FlutterSecureStorage stockage,
}) async {
  await stockage.delete(key: 'user_id');
  await PorteeCompte.definir(prefs, null);
  await LocalisationService.oublierPosition(prefs);
}

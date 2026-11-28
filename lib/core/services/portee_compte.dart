import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// À qui appartiennent les copies locales de ce téléphone (panier, favoris).
///
/// Un téléphone se partage — c'est courant ici. Sans portée, le panier et les
/// favoris vivaient sous une clé unique : après la déconnexion d'Aïssatou, le
/// visiteur suivant ouvrait le panier d'Aïssatou, avec ses produits, ses
/// quantités et ses boutiques. Les clés concernées portent donc désormais le
/// compte auquel elles appartiennent.
///
/// C'est le motif déjà retenu pour les centres d'intérêt
/// (`client_interets_proprietaire`), appliqué aux deux autres copies locales.
///
/// L'identifiant du compte est recopié dans `SharedPreferences` plutôt que lu
/// du stockage sécurisé : le panier se lit de façon **synchrone**, à la
/// construction de son service, et une lecture du trousseau ne l'est pas. Ce
/// n'est pas un secret — les centres d'intérêt y écrivent déjà le même
/// identifiant — et il ne sert qu'à choisir une clé.
class PorteeCompte {
  PorteeCompte._();

  static const String cle = 'saambiz.compte_courant';

  /// Portée d'un téléphone sur lequel personne n'est connecté.
  static const String invite = 'invite';

  /// Incrémenté à chaque changement de compte : panier et favoris, qui
  /// gardent une copie en mémoire, s'y abonnent pour la relire.
  static final ValueNotifier<int> changements = ValueNotifier<int>(0);

  /// Le compte auquel appartiennent les copies locales, ou [invite].
  static String lire(SharedPreferences prefs) {
    final portee = prefs.getString(cle);
    return (portee == null || portee.isEmpty) ? invite : portee;
  }

  /// La clé de [base] pour le compte courant.
  static String cleDe(SharedPreferences prefs, String base) =>
      '$base.${lire(prefs)}';

  /// Change de compte : `null` ou vide ramène à [invite].
  static Future<void> definir(
    SharedPreferences prefs,
    String? idCompte,
  ) async {
    final portee = (idCompte == null || idCompte.isEmpty) ? invite : idCompte;
    if (portee == lire(prefs)) return; // rien n'a changé : pas de relecture
    if (portee == invite) {
      await prefs.remove(cle);
    } else {
      await prefs.setString(cle, portee);
    }
    changements.value++;
  }
}

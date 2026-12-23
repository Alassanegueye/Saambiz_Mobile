import 'package:flutter/material.dart';

import '../theme/app_color.dart';
import '../theme/police.dart';
import 'messages.dart';

/// Ce qu'on dit à l'utilisateur quand un champ reste à remplir, à choisir ou
/// à corriger — les mêmes mots dans toute l'application.
///
/// ## La règle : le champ d'abord
///
/// Les messages disaient le geste sans dire où : « Choisissez :
/// contenances », « Complétez les caractéristiques du produit ». Sur un
/// formulaire long, l'utilisateur lit le reproche sans voir le champ.
///
/// Ici le NOM DU CHAMP ouvre la phrase, suivi de ce qu'il faut en faire :
/// « Contenances : faites votre choix. » La tournure vaut pour n'importe
/// quel libellé, au singulier comme au pluriel — aucune de ces phrases n'a
/// à deviner le genre d'un mot écrit par un administrateur.
///
/// Les phrases sortent d'ici et vont dans [afficherChampManquant] (bandeau
/// or), jamais dans `afficherErreur` (bandeau rouge) : le rouge reste aux
/// pannes, pas aux formulaires incomplets.
abstract final class Champ {
  /// Un choix à faire parmi des valeurs proposées (taille, catégorie…).
  static String choix(String champ) => '${_net(champ)} : faites votre choix.';

  /// Une information absente, à saisir ou à ajouter.
  static String manquant(String champ) =>
      '${_net(champ)} : cette information manque.';

  /// Une valeur présente mais refusée. [probleme] dit ce qui ne va pas, sans
  /// répéter le nom du champ : « doit être supérieur à 0 ».
  static String invalide(String champ, String probleme) =>
      '${_net(champ)} : ${_minuscule(_net(probleme))}.';

  /// Plusieurs choix à faire parmi des valeurs proposées : les options d'un
  /// produit, où « champs » ne voudrait rien dire pour un acheteur.
  static String choixPlusieurs(List<String> champs) {
    final noms = champs.map(_net).where((c) => c.isNotEmpty).toList();
    if (noms.isEmpty) return 'Il reste des choix à faire.';
    if (noms.length == 1) return choix(noms.first);
    return '${noms.length} choix à faire : ${noms.join(', ')}.';
  }

  /// Plusieurs champs d'un coup : leur nombre, puis leurs noms, pour que
  /// l'utilisateur sache d'emblée combien de gestes il lui reste.
  ///
  /// Un seul nom revient à [manquant] : « 1 champ à compléter : Prix »
  /// serait une façon compliquée de dire « Prix ».
  static String plusieurs(List<String> champs) {
    final noms = champs.map(_net).where((c) => c.isNotEmpty).toList();
    if (noms.isEmpty) return 'Il reste des champs à compléter.';
    if (noms.length == 1) return manquant(noms.first);
    return '${noms.length} champs à compléter : ${noms.join(', ')}.';
  }

  /// Le libellé sans sa ponctuation de fin ni son astérisque d'obligation :
  /// « Prix * » et « Prix. » écriraient « Prix * : … ».
  static String _net(String texte) {
    var t = texte.trim();
    while (t.isNotEmpty && ' .:*…'.contains(t[t.length - 1])) {
      t = t.substring(0, t.length - 1).trimRight();
    }
    return t;
  }

  static String _minuscule(String texte) =>
      texte.isEmpty ? texte : texte[0].toLowerCase() + texte.substring(1);
}

/// Ce qu'une liste de formulaire garde monté au-delà de l'écran, pour que
/// [montrerChamp] trouve le champ où il doit se rendre.
///
/// Deux mille pixels : la hauteur des formulaires les plus longs de
/// l'application (fiche produit du vendeur). Au-delà, le défilement vers un
/// champ lointain ne se ferait pas — il vaut mieux quelques widgets de plus
/// en mémoire qu'un bouton qui a l'air de ne rien faire.
const double kMargeChampsFormulaire = 2000;

/// Emmène l'utilisateur jusqu'au champ fautif.
///
/// Sans cela, un formulaire long annonce un problème que l'utilisateur ne
/// voit pas : le champ est au-dessus ou au-dessous de l'écran, et c'est à
/// lui de le chercher.
///
/// Ne fait rien si le champ n'est pas monté : le bandeau, lui, s'affiche de
/// toute façon.
///
/// ATTENTION — un formulaire posé dans une `ListView` ne construit que ce
/// qui est à l'écran, plus [kMargeChampsFormulaire] de part et d'autre. Un
/// champ plus loin n'existe pas encore, et aucun défilement ne peut viser ce
/// qui n'existe pas. D'où `cacheExtent: kMargeChampsFormulaire` sur les
/// listes qui portent un formulaire : elles gardent montés les champs
/// voisins, ceux-là mêmes qu'on veut pouvoir montrer.
Future<void> montrerChamp(GlobalKey? cle) async {
  final contexte = cle?.currentContext;
  if (contexte == null) return;
  await Scrollable.ensureVisible(
    contexte,
    duration: const Duration(milliseconds: 320),
    curve: Curves.easeOutCubic,
    // Un peu sous le haut de la zone visible : collé en haut, le champ
    // passerait sous l'en-tête des écrans qui en ont un.
    alignment: 0.12,
  );
}

/// Dit le bandeau ET emmène au champ, le geste complet en un appel.
Future<void> signalerChamp(
  BuildContext context,
  String message, {
  GlobalKey? cle,
  String titre = 'Il reste à compléter',
}) async {
  afficherChampManquant(context, message, titre: titre);
  await montrerChamp(cle);
}

/// La phrase rouge sous un champ fautif, à la façon d'un `TextFormField`.
///
/// Le bandeau passe au bout de quelques secondes ; cette ligne-là reste tant
/// que le champ n'est pas rempli, et c'est elle qui désigne le coupable
/// quand l'utilisateur revient à son formulaire.
///
/// Rien ne s'affiche — et rien ne prend de place — quand [texte] est nul.
class MessageSousChamp extends StatelessWidget {
  final String? texte;

  /// Marge au-dessus, pour décoller la phrase du champ qu'elle commente.
  final double espaceAvant;

  const MessageSousChamp(this.texte, {super.key, this.espaceAvant = 6});

  @override
  Widget build(BuildContext context) {
    final t = texte;
    return AnimatedSize(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      alignment: Alignment.topLeft,
      child: t == null || t.isEmpty
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: EdgeInsets.only(top: espaceAvant),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    size: 14,
                    color: AppColor.kErreur,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      t,
                      style: const TextStyle(
                        fontFamily: kPolice,
                        fontSize: 12,
                        height: 1.35,
                        fontWeight: FontWeight.w600,
                        color: AppColor.kErreur,
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

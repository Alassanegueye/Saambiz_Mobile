import 'package:flutter/material.dart';

import '../../../../core/theme/app_color.dart';
import '../../../../core/theme/police.dart';
import '../../data/couleur_produit.dart';

/// Une couleur de produit à l'écran : la teinte, et son nom.
///
/// LA PASTILLE NE VA JAMAIS SEULE quand elle doit être comprise. Une teinte
/// ne se lit pas de la même façon par tout le monde — daltonisme, écran au
/// soleil, deux bleus voisins — et c'est le NOM qui part dans la commande.
/// [PastilleCouleur] les montre donc ensemble ; [RangPastilles] n'affiche que
/// les teintes, pour un aperçu dans une liste, et nomme alors la couleur dans
/// son étiquette d'accessibilité.
///
/// Une couleur sans code ne reçoit pas de pastille grise de repli : montrer
/// une teinte que le vendeur n'a pas choisie serait pire que n'en montrer
/// aucune.
class PastilleCouleur extends StatelessWidget {
  final CouleurProduit couleur;
  final double taille;

  const PastilleCouleur({super.key, required this.couleur, this.taille = 18});

  @override
  Widget build(BuildContext context) {
    final teinte = couleur.couleur;
    return Container(
      padding: EdgeInsets.fromLTRB(teinte == null ? 10 : 5, 4, 10, 4),
      decoration: BoxDecoration(
        color: AppColor.kSurface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColor.kGrayscale20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (teinte != null) ...[
            _Teinte(couleur: teinte, taille: taille),
            const SizedBox(width: 7),
          ],
          Text(
            couleur.nom,
            style: const TextStyle(
              fontFamily: kPolice,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColor.kGrayscaleDark100,
            ),
          ),
        ],
      ),
    );
  }
}

/// Un aperçu des teintes d'un produit, pour une carte ou une ligne de liste.
///
/// Au-delà de [maximum], le compte des couleurs restantes remplace les
/// pastilles : une rangée qui déborde ne dit plus rien.
class RangPastilles extends StatelessWidget {
  final List<CouleurProduit> couleurs;
  final int maximum;
  final double taille;

  const RangPastilles({
    super.key,
    required this.couleurs,
    this.maximum = 4,
    this.taille = 14,
  });

  @override
  Widget build(BuildContext context) {
    final avecTeinte = couleurs.where((c) => c.couleur != null).toList();
    if (avecTeinte.isEmpty) return const SizedBox.shrink();
    final montrees = avecTeinte.take(maximum).toList();
    final reste = avecTeinte.length - montrees.length;

    return Semantics(
      // Les noms, et non « 4 pastilles » : c'est ce que la personne cherche.
      label: 'Couleurs : ${couleurs.map((c) => c.nom).join(', ')}',
      child: ExcludeSemantics(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final c in montrees) ...[
              _Teinte(couleur: c.couleur!, taille: taille),
              const SizedBox(width: 5),
            ],
            if (reste > 0)
              Text(
                '+$reste',
                style: TextStyle(
                  fontFamily: kPolice,
                  fontSize: taille * 0.72,
                  fontWeight: FontWeight.w700,
                  color: AppColor.kGrayscale40,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Le carré de couleur lui-même. Toujours bordé : sans bordure, du blanc sur
/// du blanc disparaît.
class _Teinte extends StatelessWidget {
  final Color couleur;
  final double taille;

  const _Teinte({required this.couleur, required this.taille});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: taille,
      height: taille,
      decoration: BoxDecoration(
        color: couleur,
        borderRadius: BorderRadius.circular(taille * 0.32),
        border: Border.all(color: AppColor.kGrayscale20),
      ),
    );
  }
}

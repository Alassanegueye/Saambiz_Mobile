import 'package:flutter/material.dart';

import '../constants/devises.dart';
import '../theme/app_color.dart';
import '../theme/police.dart';

/// Les prix d'affichage dans d'autres devises, sous le prix en francs.
///
/// ── POURQUOI LA MENTION SOUS LES PASTILLES ──
///
/// Ces montants sont saisis par le vendeur, pas convertis depuis un taux de
/// change : « 12 € » est ce qu'il demande, pas la contrepartie du jour de
/// son prix en francs. Et quoi qu'affichent ces pastilles, c'est le prix en
/// francs qui est encaissé. Un client qui lit « 12 € » et se voit prélever
/// des francs doit l'avoir su avant de toucher le bouton, pas après.
///
/// Rien ne s'affiche quand le vendeur n'a renseigné que son prix en francs.
class PrixEnDevises extends StatelessWidget {
  final List<PrixDevise> prix;

  /// Taille du texte des pastilles ; la mention suit.
  final double taille;

  const PrixEnDevises(this.prix, {super.key, this.taille = 13});

  @override
  Widget build(BuildContext context) {
    final lisibles = prix.where((p) => p.prix > 0).toList();
    if (lisibles.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in lisibles)
              DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColor.kBackground,
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: AppColor.kLine),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  child: Text(
                    p.affichage,
                    style: TextStyle(
                      fontFamily: kPolice,
                      fontSize: taille,
                      fontWeight: FontWeight.w700,
                      color: AppColor.kPrimary,
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Prix indicatifs donnés par le vendeur. Le paiement se fait en '
          'francs CFA.',
          style: TextStyle(
            fontFamily: kPolice,
            fontSize: taille - 1.5,
            height: 1.4,
            color: AppColor.kGrayscale40,
          ),
        ),
      ],
    );
  }
}

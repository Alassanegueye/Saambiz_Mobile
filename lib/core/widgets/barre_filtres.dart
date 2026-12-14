import 'package:flutter/material.dart';

import '../theme/app_color.dart';
import '../theme/police.dart';

/// Les pièces d'une barre de filtres : le bouton qui ouvre la feuille, une
/// puce qui porte un compte, un réglage posé qu'on retire, et l'intertitre
/// d'un jour.
///
/// Partagées par les écrans Notifications et Messages, qui se filtrent de
/// la même façon et doivent s'en donner l'air. Les puces de base restent
/// dans `ui_kit.dart` : ici, seulement ce qui tient à une barre de filtres.

class BoutonFeuilleFiltres extends StatelessWidget {
  final int reglages;
  final VoidCallback onTap;
  const BoutonFeuilleFiltres({
    super.key,
    required this.reglages,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final pose = reglages > 0;
    return Material(
      color: pose ? AppColor.kPrimary : AppColor.kWhite,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: pose ? AppColor.kPrimary : AppColor.kGrayscale20,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.tune_rounded,
                size: 16,
                color: pose ? AppColor.kSecondary : AppColor.kPrimary,
              ),
              const SizedBox(width: 6),
              Text(
                'Filtrer',
                style: TextStyle(
                  fontFamily: kPolice,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: pose ? AppColor.kWhite : AppColor.kGrayscaleDark100,
                ),
              ),
              if (pose) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: AppColor.kSecondary,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$reglages',
                    style: const TextStyle(
                      fontFamily: kPolice,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: AppColor.kPrimary,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Une puce qui porte un compte venu du serveur, « Non lues (4) ».
///
/// Le compte est celui de la boite entiere, pas celui de la page affichee :
/// c'est ce que l'on veut savoir avant de filtrer.
class PuceCompte extends StatelessWidget {
  final String libelle;
  final bool active;
  final int nombre;
  final VoidCallback onTap;
  const PuceCompte({
    super.key,
    required this.libelle,
    required this.active,
    required this.nombre,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active ? AppColor.kPrimary : AppColor.kWhite,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: active ? AppColor.kPrimary : AppColor.kGrayscale20,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                libelle,
                style: TextStyle(
                  fontFamily: kPolice,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: active ? AppColor.kWhite : AppColor.kGrayscaleDark100,
                ),
              ),
              if (nombre > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: active
                        ? AppColor.kSecondary
                        : AppColor.kPrimaryLight,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$nombre',
                    style: const TextStyle(
                      fontFamily: kPolice,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: AppColor.kPrimary,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Un réglage posé, qu'on retire d'un appui sur la croix.
class PuceActive extends StatelessWidget {
  final String libelle;
  final IconData? icone;
  final VoidCallback onRetirer;
  const PuceActive({
    super.key,
    required this.libelle,
    required this.onRetirer,
    this.icone,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColor.kPrimary,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onRetirer,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 8, 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icone != null) ...[
                Icon(icone, size: 13, color: AppColor.kSecondary),
                const SizedBox(width: 5),
              ],
              Text(
                libelle,
                style: const TextStyle(
                  fontFamily: kPolice,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColor.kWhite,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.close_rounded, size: 14, color: AppColor.kWhite),
            ],
          ),
        ),
      ),
    );
  }
}

/// L'intertitre d'un jour : le jour, un filet, le nombre de lignes.
class EnteteJour extends StatelessWidget {
  final String jour;
  final int nombre;
  final bool premier;
  const EnteteJour({
    super.key,
    required this.jour,
    required this.nombre,
    required this.premier,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(4, premier ? 10 : 20, 4, 10),
      child: Row(
        children: [
          Text(
            jour.toUpperCase(),
            style: const TextStyle(
              fontFamily: kPolice,
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
              color: AppColor.kGrayscale40,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(child: Divider(height: 1, color: AppColor.kLine)),
          const SizedBox(width: 10),
          Text(
            '$nombre',
            style: const TextStyle(
              fontFamily: kPolice,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: AppColor.kGrayscale30,
            ),
          ),
        ],
      ),
    );
  }
}

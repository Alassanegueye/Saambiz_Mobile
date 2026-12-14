import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_color.dart';
import '../../../../core/theme/police.dart';
import '../filtres_promotions.dart';

/// Une puce de filtre : blanche au repos, marine une fois choisie.
///
/// Sert aussi bien à la rangée de l'écran qu'aux choix de la feuille, pour
/// que « sélectionné » se reconnaisse d'un seul coup d'œil partout.
class PuceFiltre extends StatelessWidget {
  final String libelle;
  final bool choisie;
  final IconData? icone;
  final VoidCallback onTap;

  const PuceFiltre({
    super.key,
    required this.libelle,
    required this.choisie,
    required this.onTap,
    this.icone,
  });

  @override
  Widget build(BuildContext context) {
    final couleurTexte = choisie ? AppColor.kWhite : AppColor.kGrayscale60;
    return Material(
      color: choisie ? AppColor.kPrimary : AppColor.kWhite,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: choisie ? AppColor.kPrimary : AppColor.kGrayscale20,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icone != null) ...[
                Icon(icone, size: 14, color: couleurTexte),
                const SizedBox(width: 5),
              ],
              Text(
                libelle,
                style: TextStyle(
                  fontFamily: kPolice,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: couleurTexte,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// La feuille de filtres des promotions : tri, remise, prix, échéance.
///
/// Elle travaille sur une copie des réglages et ne rend quelque chose que
/// lorsqu'on valide — refermer d'un geste laisse donc la liste intacte.
/// [compter] donne le nombre de promotions que les réglages en cours
/// laisseraient, pour que le bouton annonce le résultat AVANT de fermer.
class FeuilleFiltresPromotions extends StatefulWidget {
  final FiltresPromotions filtres;
  final int Function(FiltresPromotions) compter;

  const FeuilleFiltresPromotions({
    super.key,
    required this.filtres,
    required this.compter,
  });

  @override
  State<FeuilleFiltresPromotions> createState() =>
      _FeuilleFiltresPromotionsState();
}

class _FeuilleFiltresPromotionsState extends State<FeuilleFiltresPromotions> {
  late FiltresPromotions _reglages = widget.filtres;
  late final TextEditingController _min = TextEditingController(
    text: _montant(widget.filtres.prixMin),
  );
  late final TextEditingController _max = TextEditingController(
    text: _montant(widget.filtres.prixMax),
  );

  static String _montant(double? valeur) =>
      valeur == null ? '' : valeur.round().toString();

  @override
  void dispose() {
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  void _majPrix() {
    // Un champ vidé retire la borne : c'est la seule façon de revenir en
    // arrière sans rouvrir la feuille.
    setState(() {
      _reglages = _reglages.copyWith(
        prixMin: double.tryParse(_min.text.trim()),
        prixMax: double.tryParse(_max.text.trim()),
      );
    });
  }

  void _reinitialiser() {
    _min.clear();
    _max.clear();
    setState(() => _reglages = _reglages.sansReglages);
  }

  @override
  Widget build(BuildContext context) {
    final nombre = widget.compter(_reglages);
    return Padding(
      // Le clavier des champs de prix ne doit pas couvrir le bouton.
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColor.kWhite,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColor.kGrayscale20,
                      borderRadius: BorderRadius.circular(999),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Filtrer',
                        style: TextStyle(
                          fontFamily: kPolice,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppColor.kGrayscaleDark100,
                        ),
                      ),
                    ),
                    if (_reglages.nombreDeReglages > 0)
                      TextButton(
                        onPressed: _reinitialiser,
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(0, 36),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text(
                          'Réinitialiser',
                          style: TextStyle(
                            fontFamily: kPolice,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColor.kGrayscale40,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),

                _titre('Trier par'),
                _puces([
                  for (final tri in TriPromotions.values)
                    PuceFiltre(
                      libelle: tri.libelle,
                      choisie: _reglages.tri == tri,
                      onTap: () => setState(
                        () => _reglages = _reglages.copyWith(tri: tri),
                      ),
                    ),
                ]),

                _titre('Réduction'),
                _puces([
                  for (final palier in paliersRemise)
                    PuceFiltre(
                      libelle: libellePalierRemise(palier),
                      choisie: _reglages.remiseMin == palier,
                      onTap: () => setState(
                        () => _reglages = _reglages.copyWith(remiseMin: palier),
                      ),
                    ),
                ]),

                _titre('Prix (FCFA)'),
                Row(
                  children: [
                    Expanded(child: _champPrix(_min, 'Minimum')),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 10),
                      child: Text(
                        'à',
                        style: TextStyle(
                          fontFamily: kPolice,
                          fontSize: 13,
                          color: AppColor.kGrayscale40,
                        ),
                      ),
                    ),
                    Expanded(child: _champPrix(_max, 'Sans limite')),
                  ],
                ),

                _titre('Fin de la promotion'),
                _puces([
                  for (final fin in FinPromotions.values)
                    PuceFiltre(
                      libelle: fin.libelle,
                      choisie: _reglages.fin == fin,
                      onTap: () => setState(
                        () => _reglages = _reglages.copyWith(fin: fin),
                      ),
                    ),
                ]),

                const SizedBox(height: 20),
                SizedBox(
                  height: 50,
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () => Navigator.of(context).pop(_reglages),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColor.kPrimary,
                      foregroundColor: AppColor.kWhite,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      switch (nombre) {
                        0 => 'Aucune promotion',
                        1 => 'Voir la promotion',
                        _ => 'Voir les $nombre promotions',
                      },
                      style: const TextStyle(
                        fontFamily: kPolice,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _titre(String texte) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 8),
    child: Text(
      texte,
      style: const TextStyle(
        fontFamily: kPolice,
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        color: AppColor.kGrayscale40,
      ),
    ),
  );

  Widget _puces(List<Widget> enfants) =>
      Wrap(spacing: 8, runSpacing: 8, children: enfants);

  Widget _champPrix(TextEditingController controleur, String exemple) {
    return TextField(
      controller: controleur,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      onChanged: (_) => _majPrix(),
      style: const TextStyle(
        fontFamily: kPolice,
        fontSize: 13.5,
        color: AppColor.kGrayscaleDark100,
      ),
      decoration: InputDecoration(
        hintText: exemple,
        hintStyle: const TextStyle(
          fontFamily: kPolice,
          fontSize: 13,
          color: AppColor.kGrayscale30,
        ),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 13,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColor.kGrayscale20),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColor.kPrimary),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppColor.kGrayscale20),
        ),
      ),
    );
  }
}

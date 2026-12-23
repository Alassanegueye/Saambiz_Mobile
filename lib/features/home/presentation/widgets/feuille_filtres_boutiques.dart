import 'package:flutter/material.dart';

import '../../../../core/theme/app_color.dart';
import '../../../../core/theme/police.dart';
import '../../../../core/widgets/ui_kit.dart';
import '../filtres_boutiques.dart';

/// La feuille de tri et de filtres d'une liste de boutiques.
///
/// Elle travaille sur une copie des réglages et ne rend quelque chose qu'à la
/// validation : refermer d'un geste laisse la liste telle qu'elle était.
/// [compter] dit combien de boutiques les réglages en cours laisseraient,
/// pour que le bouton annonce le résultat AVANT de fermer.
///
/// Les sections ne s'affichent que lorsqu'elles ont de quoi choisir : une
/// liste où toutes les boutiques sont à Dakar n'a pas de filtre « Ville »,
/// et une liste sans aucune note n'offre pas « Mieux notées ».
class FeuilleFiltresBoutiques extends StatefulWidget {
  final FiltresBoutiques filtres;

  /// Toutes les boutiques de la section, filtres non appliqués : c'est d'elles
  /// que se déduisent les choix proposés.
  final List<Map<String, dynamic>> boutiques;

  /// La clé de section du serveur (« suivies », « proches »…), qui donne son
  /// nom au tri d'origine.
  final String? cleSection;

  final int Function(FiltresBoutiques) compter;

  const FeuilleFiltresBoutiques({
    super.key,
    required this.filtres,
    required this.boutiques,
    required this.compter,
    this.cleSection,
  });

  @override
  State<FeuilleFiltresBoutiques> createState() =>
      _FeuilleFiltresBoutiquesState();
}

class _FeuilleFiltresBoutiquesState extends State<FeuilleFiltresBoutiques> {
  late FiltresBoutiques _reglages = widget.filtres;

  late final List<TriBoutiques> _tris = trisDisponibles(widget.boutiques);
  late final List<String> _categories = categoriesDisponibles(widget.boutiques);
  late final List<String> _villes = villesDisponibles(widget.boutiques);

  /// Le badge n'a d'intérêt que si la liste en contient et n'en est pas
  /// entièrement faite : sinon le filtre ne retire rien, ou tout.
  late final bool _badgeUtile =
      widget.boutiques.any((b) => b['verifiee'] == true) &&
      widget.boutiques.any((b) => b['verifiee'] != true);

  @override
  Widget build(BuildContext context) {
    final nombre = widget.compter(_reglages);
    return DecoratedBox(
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
                      'Trier et filtrer',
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
                      onPressed: () =>
                          setState(() => _reglages = _reglages.sansReglages),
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

              _titre('Trier par'),
              _puces([
                for (final tri in _tris)
                  PuceFiltre(
                    libelle: tri == TriBoutiques.defaut
                        ? libelleTriDefaut(widget.cleSection)
                        : tri.libelle,
                    active: _reglages.tri == tri,
                    onTap: () =>
                        setState(() => _reglages = _reglages.copyWith(tri: tri)),
                  ),
              ]),

              if (_categories.length > 1) ...[
                _titre('Catégorie'),
                _puces([
                  PuceFiltre(
                    libelle: 'Toutes',
                    active: _reglages.categorie == null,
                    onTap: () => setState(
                      () => _reglages = _reglages.copyWith(categorie: null),
                    ),
                  ),
                  for (final categorie in _categories)
                    PuceFiltre(
                      libelle: categorie,
                      active: _reglages.categorie == categorie,
                      onTap: () => setState(
                        () => _reglages = _reglages.copyWith(
                          // Retoucher la puce déjà choisie la retire : on
                          // revient à « Toutes » sans la viser.
                          categorie: _reglages.categorie == categorie
                              ? null
                              : categorie,
                        ),
                      ),
                    ),
                ]),
              ],

              if (_villes.length > 1) ...[
                _titre('Ville'),
                _puces([
                  PuceFiltre(
                    libelle: 'Toutes',
                    active: _reglages.ville == null,
                    onTap: () => setState(
                      () => _reglages = _reglages.copyWith(ville: null),
                    ),
                  ),
                  for (final ville in _villes)
                    PuceFiltre(
                      libelle: ville,
                      active: _reglages.ville == ville,
                      onTap: () => setState(
                        () => _reglages = _reglages.copyWith(
                          ville: _reglages.ville == ville ? null : ville,
                        ),
                      ),
                    ),
                ]),
              ],

              if (_badgeUtile) ...[
                _titre('Confiance'),
                _puces([
                  PuceFiltre(
                    libelle: 'Boutiques vérifiées',
                    icone: Icons.verified_rounded,
                    active: _reglages.verifieesSeulement,
                    onTap: () => setState(
                      () => _reglages = _reglages.copyWith(
                        verifieesSeulement: !_reglages.verifieesSeulement,
                      ),
                    ),
                  ),
                ]),
              ],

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
                      0 => 'Aucune boutique',
                      1 => 'Voir la boutique',
                      _ => 'Voir les $nombre boutiques',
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
}

/// Ouvre la feuille et rend les réglages validés, ou `null` si elle a été
/// refermée sans valider.
Future<FiltresBoutiques?> ouvrirFiltresBoutiques(
  BuildContext context, {
  required FiltresBoutiques filtres,
  required List<Map<String, dynamic>> boutiques,
  required int Function(FiltresBoutiques) compter,
  String? cleSection,
}) {
  return showModalBottomSheet<FiltresBoutiques>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => FeuilleFiltresBoutiques(
      filtres: filtres,
      boutiques: boutiques,
      compter: compter,
      cleSection: cleSection,
    ),
  );
}

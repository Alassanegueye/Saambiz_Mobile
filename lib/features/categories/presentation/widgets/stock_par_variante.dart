import 'package:saambiz/core/theme/app_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../catalogue/data/variante_produit.dart';
import '../../data/couleur_produit.dart';
import '../../data/nuancier.dart';
import 'pastille_couleur.dart';

/// « Combien en M ? Combien en XL ? » — le stock, déclinaison par déclinaison.
///
/// ── LE PROBLÈME QUE CET ENCADRÉ RÈGLE ──
///
/// Un boubou décliné en S/M/L/XL et quatre couleurs n'a pas un stock, il en a
/// seize. Avec un seul nombre, le vendeur annonçait dix pièces sans dire
/// lesquelles : le client prenait le XL rouge qu'il n'avait plus, payait, et
/// la commande finissait annulée. C'est la première cause de litige dans
/// l'habillement.
///
/// ── CE QUI RESTE FACULTATIF ──
///
/// Rien n'oblige le vendeur à décliner. L'interrupteur est éteint par défaut,
/// et une fiche sans déclinaison se comporte exactement comme avant : un seul
/// nombre, saisi à la main. Celui qui vend des sacs à main n'a rien à faire
/// d'une matrice, et on ne la lui impose pas.
///
/// ── POURQUOI LE VENDEUR CHOISIT SES AXES ──
///
/// Beaucoup ne suivent leur stock que par taille, la couleur se réglant à la
/// commande. Imposer le produit cartésien complet leur ferait remplir vingt
/// cases pour en renseigner quatre, et la plupart abandonneraient — on aurait
/// alors construit la fonctionnalité pour personne.
class StockParVariante extends StatefulWidget {
  /// Les options de la fiche, telles que le formulaire les tient
  /// (`{ tailles: [...], couleurs: [{code, nom}] }`).
  final Map<String, dynamic> attributs;

  /// Les libellés de la catégorie, pour nommer les axes (`tailles` → Tailles).
  final Map<String, String> libelles;

  /// Les déclinaisons déjà enregistrées, à l'ouverture d'une fiche existante.
  final List<VarianteProduit> initiales;

  /// `null` quand le vendeur reste en stock unique ; sinon la liste à envoyer.
  final ValueChanged<List<Map<String, dynamic>>?> onChanged;

  const StockParVariante({
    super.key,
    required this.attributs,
    required this.libelles,
    required this.initiales,
    required this.onChanged,
  });

  @override
  State<StockParVariante> createState() => _StockParVarianteState();
}

class _StockParVarianteState extends State<StockParVariante> {
  late bool _actif = widget.initiales.isNotEmpty;

  /// Les clés de spécification suivies : celles des déclinaisons existantes à
  /// l'ouverture, sinon toutes.
  late Set<String> _axes = _axesInitiaux();

  /// Les quantités saisies, par SIGNATURE de combinaison — la même qu'en base.
  /// Elle est stable : changer d'axes, ou renommer « ecru » en « Écru », ne
  /// perd pas ce que le vendeur a déjà tapé.
  final Map<String, TextEditingController> _quantites = {};

  Map<String, List<String>> get _disponibles =>
      valeursDeclinables(widget.attributs);

  Set<String> _axesInitiaux() {
    if (widget.initiales.isEmpty) return _disponibles.keys.toSet();
    final cles = <String>{};
    for (final v in widget.initiales) {
      cles.addAll(v.combinaison.keys);
    }
    return cles;
  }

  @override
  void initState() {
    super.initState();
    for (final v in widget.initiales) {
      _quantites[signatureDe(v.combinaison)] = TextEditingController(
        text: v.quantite.toString(),
      );
    }
  }

  @override
  void didUpdateWidget(StockParVariante ancien) {
    super.didUpdateWidget(ancien);
    // Le vendeur vient d'ajouter une taille ou une couleur plus haut dans le
    // formulaire : un axe qui apparaît entre dans le suivi, un axe disparu en
    // sort. Sans cela, ajouter les couleurs après coup n'aurait aucun effet.
    final possibles = _disponibles.keys.toSet();
    final anciensPossibles = valeursDeclinables(ancien.attributs).keys.toSet();
    final apparus = possibles.difference(anciensPossibles);
    final voulus = _axes.intersection(possibles)..addAll(apparus);
    if (voulus.length != _axes.length || !voulus.containsAll(_axes)) {
      _axes = voulus.isEmpty ? possibles : voulus;
    }
  }

  @override
  void dispose() {
    for (final c in _quantites.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// Les combinaisons à afficher, d'après les axes retenus.
  List<Map<String, String>> get _lignes {
    final retenus = <String, List<String>>{};
    for (final entree in _disponibles.entries) {
      if (_axes.contains(entree.key)) retenus[entree.key] = entree.value;
    }
    return combinaisonsDe(retenus);
  }

  TextEditingController _controleur(String signature) =>
      _quantites.putIfAbsent(signature, () => TextEditingController());

  int get _total {
    var somme = 0;
    for (final combinaison in _lignes) {
      somme += int.tryParse(_controleur(signatureDe(combinaison)).text) ?? 0;
    }
    return somme;
  }

  void _prevenir() {
    if (!_actif) {
      widget.onChanged(null);
      return;
    }
    widget.onChanged([
      for (final combinaison in _lignes)
        {
          'combinaison': combinaison,
          'quantite':
              int.tryParse(_controleur(signatureDe(combinaison)).text) ?? 0,
        },
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final axesPossibles = _disponibles;
    // Sans option à décliner, il n'y a rien à proposer : le vendeur de sacs à
    // main ne doit pas voir cet encadré du tout.
    if (axesPossibles.isEmpty) return const SizedBox.shrink();

    final lignes = _lignes;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColor.kSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColor.kLine),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Stock par déclinaison',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                        color: AppColor.kPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _actif
                          ? 'La quantité plus haut devient la somme de vos déclinaisons.'
                          : 'Pour dire ce qu\'il vous reste en M, en XL…',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColor.kGrayscale40,
                      ),
                    ),
                  ],
                ),
              ),
              Switch(
                value: _actif,
                activeTrackColor: AppColor.kPrimary,
                onChanged: (v) {
                  setState(() => _actif = v);
                  _prevenir();
                },
              ),
            ],
          ),
          if (_actif) ...[
            if (axesPossibles.length > 1) ...[
              const SizedBox(height: 10),
              const Text(
                'Suivre le stock par :',
                style: TextStyle(fontSize: 12, color: AppColor.kGrayscale40),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final cle in axesPossibles.keys)
                    _PuceAxe(
                      libelle: widget.libelles[cle] ?? cle,
                      choisi: _axes.contains(cle),
                      onTap: () {
                        setState(() {
                          if (_axes.contains(cle)) {
                            // Le dernier axe ne se retire pas : sans axe, il
                            // n'y aurait plus rien à compter.
                            if (_axes.length > 1) _axes.remove(cle);
                          } else {
                            _axes.add(cle);
                          }
                        });
                        _prevenir();
                      },
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            if (lignes.isEmpty)
              const Text(
                'Ajoutez d\'abord des tailles ou des couleurs ci-dessus.',
                style: TextStyle(fontSize: 12, color: AppColor.kGrayscale40),
              )
            else ...[
              for (final combinaison in lignes)
                _LigneVariante(
                  combinaison: combinaison,
                  controleur: _controleur(signatureDe(combinaison)),
                  onChanged: () {
                    setState(() {});
                    _prevenir();
                  },
                ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Total',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColor.kPrimary,
                    ),
                  ),
                  Text(
                    '$_total en stock',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColor.kPrimary,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _PuceAxe extends StatelessWidget {
  final String libelle;
  final bool choisi;
  final VoidCallback onTap;
  const _PuceAxe({
    required this.libelle,
    required this.choisi,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: choisi ? AppColor.kPrimary : AppColor.kPrimaryLight,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: choisi ? AppColor.kPrimary : AppColor.kLine,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              choisi ? Icons.check_rounded : Icons.add_rounded,
              size: 15,
              color: choisi ? Colors.white : AppColor.kGrayscale40,
            ),
            const SizedBox(width: 5),
            Text(
              libelle,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: choisi ? Colors.white : AppColor.kGrayscale40,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Une ligne de la matrice : « M / Écru » et sa quantité.
class _LigneVariante extends StatelessWidget {
  final Map<String, String> combinaison;
  final TextEditingController controleur;
  final VoidCallback onChanged;

  const _LigneVariante({
    required this.combinaison,
    required this.controleur,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                for (final valeur in combinaison.values)
                  // La couleur se montre, elle ne se lit pas : la pastille dit
                  // « Écru » mieux que le mot.
                  if (codeDuNom(valeur) != null)
                    PastilleCouleur(
                      couleur: CouleurProduit(
                        code: codeDuNom(valeur),
                        nom: valeur,
                      ),
                      taille: 13,
                    )
                  else
                    Text(
                      valeur,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColor.kPrimary,
                      ),
                    ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          SizedBox(
            width: 74,
            child: TextField(
              controller: controleur,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              textAlign: TextAlign.center,
              onChanged: (_) => onChanged(),
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: AppColor.kPrimary,
              ),
              decoration: InputDecoration(
                hintText: '0',
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 10,
                ),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: AppColor.kLine),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: AppColor.kLine),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: AppColor.kPrimary),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

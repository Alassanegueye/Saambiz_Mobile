import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_color.dart';
import '../../../../core/theme/police.dart';
import '../../data/couleur_produit.dart';
import '../../data/nuancier.dart';

/// La feuille où le vendeur choisit les couleurs de son produit.
///
/// Deux gestes, dans cet ordre : on choisit des teintes, puis on les nomme.
/// Le nom est ce que le client lira et ce qui partira dans la commande —
/// « Terracotta » dit quelque chose que `#e67e22` ne dit pas. Il est donc
/// proposé, jamais imposé : le vendeur réécrit ce qu'il veut.
///
/// Elle travaille sur une copie et ne rend quelque chose qu'à la validation :
/// refermer d'un geste laisse le produit intact.
class FeuilleCouleurs extends StatefulWidget {
  final List<CouleurProduit> couleurs;

  const FeuilleCouleurs({super.key, required this.couleurs});

  @override
  State<FeuilleCouleurs> createState() => _FeuilleCouleursState();
}

class _FeuilleCouleursState extends State<FeuilleCouleurs> {
  late final List<CouleurProduit> _choisies = List.of(widget.couleurs);
  final _noms = <int, TextEditingController>{};

  /// Au-delà, la liste devient illisible pour le client et le serveur
  /// tranche de toute façon.
  static const _max = 12;

  @override
  void dispose() {
    for (final c in _noms.values) {
      c.dispose();
    }
    super.dispose();
  }

  TextEditingController _controleur(int i) =>
      _noms.putIfAbsent(i, () => TextEditingController(text: _choisies[i].nom));

  /// Les contrôleurs sont indexés : retirer une couleur du milieu décalerait
  /// les noms d'un cran. On les reconstruit après chaque retrait.
  void _reindexer() {
    for (final c in _noms.values) {
      c.dispose();
    }
    _noms.clear();
  }

  void _basculer(Teinte t) {
    setState(() {
      final existante = _choisies.indexWhere((c) => c.code == t.code);
      if (existante >= 0) {
        _choisies.removeAt(existante);
        _reindexer();
      } else if (_choisies.length < _max) {
        _choisies.add(CouleurProduit(code: t.code, nom: t.nom));
      }
    });
  }

  void _retirer(int i) {
    setState(() {
      _choisies.removeAt(i);
      _reindexer();
    });
  }

  Future<void> _autreCouleur() async {
    final choisie = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _AutreCouleur(),
    );
    if (choisie == null || !mounted) return;
    final couleur = CouleurProduit(code: choisie, nom: nomSuggere(choisie));
    if (CouleurProduit.dejaChoisie(_choisies, couleur)) return;
    setState(() {
      if (_choisies.length < _max) _choisies.add(couleur);
    });
  }

  /// Ce qui sort de la feuille : les couleurs, avec les noms tels qu'ils sont
  /// dans les champs. Un nom effacé reprend celui du nuancier plutôt que de
  /// partir vide — une couleur sans nom ne se choisit pas.
  List<CouleurProduit> get _resultat => [
    for (var i = 0; i < _choisies.length; i++)
      CouleurProduit(
        code: _choisies[i].code,
        nom: _controleur(i).text.trim().isEmpty
            ? (nomDuCode(_choisies[i].code) ?? _choisies[i].nom)
            : _controleur(i).text.trim(),
      ),
  ];

  @override
  Widget build(BuildContext context) {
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
                      'Couleurs',
                      style: TextStyle(
                        fontFamily: kPolice,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppColor.kGrayscaleDark100,
                      ),
                    ),
                  ),
                  Text(
                    _choisies.isEmpty
                        ? 'Aucune'
                        : '${_choisies.length} choisie${_choisies.length > 1 ? 's' : ''}',
                    style: const TextStyle(
                      fontFamily: kPolice,
                      fontSize: 12.5,
                      color: AppColor.kGrayscale40,
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final t in nuancier)
                    _PastilleNuancier(
                      teinte: t,
                      choisie: _choisies.any((c) => c.code == t.code),
                      onTap: () => _basculer(t),
                    ),
                ],
              ),

              const SizedBox(height: 14),
              Material(
                color: AppColor.kWhite,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  onTap: _autreCouleur,
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColor.kGrayscale20),
                    ),
                    child: const Row(
                      children: [
                        Icon(
                          Icons.colorize_rounded,
                          size: 17,
                          color: AppColor.kPrimary,
                        ),
                        SizedBox(width: 9),
                        Expanded(
                          child: Text(
                            'Autre couleur',
                            style: TextStyle(
                              fontFamily: kPolice,
                              fontSize: 13,
                              color: AppColor.kGrayscaleDark100,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: AppColor.kGrayscale30,
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              if (_choisies.isNotEmpty) ...[
                const Padding(
                  padding: EdgeInsets.only(top: 20, bottom: 4),
                  child: Text(
                    'Nommez vos couleurs',
                    style: TextStyle(
                      fontFamily: kPolice,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppColor.kGrayscale40,
                    ),
                  ),
                ),
                const Text(
                  'C’est ce nom que le client lira sur sa commande.',
                  style: TextStyle(
                    fontFamily: kPolice,
                    fontSize: 11.5,
                    color: AppColor.kGrayscale30,
                  ),
                ),
                const SizedBox(height: 10),
                for (var i = 0; i < _choisies.length; i++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: _LigneNom(
                      couleur: _choisies[i],
                      controleur: _controleur(i),
                      onRetirer: () => _retirer(i),
                    ),
                  ),
              ],

              const SizedBox(height: 18),
              SizedBox(
                height: 50,
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(_resultat),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColor.kPrimary,
                    foregroundColor: AppColor.kWhite,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    _choisies.isEmpty
                        ? 'Ne proposer aucune couleur'
                        : 'Enregistrer les couleurs',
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
}

/// Une teinte du nuancier, cochée d'un appui.
class _PastilleNuancier extends StatelessWidget {
  final Teinte teinte;
  final bool choisie;
  final VoidCallback onTap;

  const _PastilleNuancier({
    required this.teinte,
    required this.choisie,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final couleur = teinte.couleur;
    // Une coche blanche sur du blanc ne se voit pas : elle suit la clarté du
    // fond, calculée et non devinée.
    final sombre = couleur.computeLuminance() < 0.5;
    return Semantics(
      label: teinte.nom,
      selected: choisie,
      button: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: couleur,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: AppColor.kGrayscale20),
          ),
          foregroundDecoration: choisie
              ? BoxDecoration(
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: AppColor.kPrimary, width: 2.5),
                )
              : null,
          child: choisie
              ? Icon(
                  Icons.check_rounded,
                  size: 18,
                  color: sombre ? AppColor.kWhite : AppColor.kPrimary,
                )
              : null,
        ),
      ),
    );
  }
}

/// Une couleur choisie, et le champ où le vendeur la nomme.
class _LigneNom extends StatelessWidget {
  final CouleurProduit couleur;
  final TextEditingController controleur;
  final VoidCallback onRetirer;

  const _LigneNom({
    required this.couleur,
    required this.controleur,
    required this.onRetirer,
  });

  @override
  Widget build(BuildContext context) {
    final teinte = couleur.couleur;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColor.kGrayscale20),
      ),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              // Sans code, pas de pastille : un gris inventé ferait croire à
              // une teinte que le vendeur n'a pas choisie.
              color: teinte ?? AppColor.kSurface,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: AppColor.kGrayscale20),
            ),
            child: teinte == null
                ? const Icon(
                    Icons.help_outline_rounded,
                    size: 15,
                    color: AppColor.kGrayscale30,
                  )
                : null,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: TextField(
              controller: controleur,
              maxLength: 40,
              style: const TextStyle(
                fontFamily: kPolice,
                fontSize: 13,
                color: AppColor.kGrayscaleDark100,
              ),
              decoration: const InputDecoration(
                isDense: true,
                counterText: '',
                // Les trois bordures, et pas seulement `border` : le thème de
                // l'application pose les siennes sur `enabled` et `focused`,
                // et elles dessineraient un cadre dans le cadre.
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(vertical: 10),
                hintText: 'Nom de la couleur',
                hintStyle: TextStyle(
                  fontFamily: kPolice,
                  fontSize: 13,
                  color: AppColor.kGrayscale30,
                ),
              ),
            ),
          ),
          IconButton(
            onPressed: onRetirer,
            icon: const Icon(Icons.close_rounded, size: 18),
            color: AppColor.kGrayscale40,
            tooltip: 'Retirer cette couleur',
            visualDensity: VisualDensity.compact,
          ),
        ],
      ),
    );
  }
}

/// Le choix d'une teinte libre : deux réglages, ou le code écrit à la main.
///
/// Pas de carré de saturation à faire glisser : sur un téléphone tenu d'une
/// main, au marché, deux curseurs se manœuvrent et un carré se rate.
class _AutreCouleur extends StatefulWidget {
  const _AutreCouleur();

  @override
  State<_AutreCouleur> createState() => _AutreCouleurState();
}

class _AutreCouleurState extends State<_AutreCouleur> {
  double _teinte = 20;
  double _clarte = 0.5;
  double _saturation = 0.8;
  final _hexa = TextEditingController();

  @override
  void initState() {
    super.initState();
    _hexa.text = _code;
  }

  @override
  void dispose() {
    _hexa.dispose();
    super.dispose();
  }

  Color get _couleur =>
      HSLColor.fromAHSL(1, _teinte, _saturation, _clarte).toColor();

  String get _code =>
      // ignore: deprecated_member_use
      '#${(_couleur.value & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  void _depuisCurseurs() {
    setState(() {});
    _hexa.text = _code;
  }

  /// Un code tapé à la main reprend la main sur les curseurs, qui se
  /// replacent dessus : sans cela, le moindre geste écraserait la saisie.
  void _depuisHexa(String texte) {
    final c = couleurDeCode(texte.startsWith('#') ? texte : '#$texte');
    if (c == null) return;
    final hsl = HSLColor.fromColor(c);
    setState(() {
      _teinte = hsl.hue;
      _saturation = hsl.saturation;
      _clarte = hsl.lightness;
    });
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColor.kWhite,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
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
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: _couleur,
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: AppColor.kGrayscale20),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Autre couleur',
                          style: TextStyle(
                            fontFamily: kPolice,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: AppColor.kGrayscaleDark100,
                          ),
                        ),
                        Text(
                          'Proche de ${nomSuggere(_code)}',
                          style: const TextStyle(
                            fontFamily: kPolice,
                            fontSize: 12,
                            color: AppColor.kGrayscale40,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 16),
              _curseur('Teinte', _teinte, 0, 360, (v) {
                _teinte = v;
                _depuisCurseurs();
              }),
              _curseur('Intensité', _saturation, 0, 1, (v) {
                _saturation = v;
                _depuisCurseurs();
              }),
              _curseur('Clarté', _clarte, 0, 1, (v) {
                _clarte = v;
                _depuisCurseurs();
              }),

              const SizedBox(height: 10),
              TextField(
                controller: _hexa,
                onChanged: _depuisHexa,
                maxLength: 7,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp('[#0-9a-fA-F]')),
                ],
                style: const TextStyle(
                  fontFamily: kPolice,
                  fontSize: 13.5,
                  color: AppColor.kGrayscaleDark100,
                ),
                decoration: InputDecoration(
                  isDense: true,
                  counterText: '',
                  labelText: 'Code de la couleur',
                  labelStyle: const TextStyle(
                    fontFamily: kPolice,
                    fontSize: 12.5,
                    color: AppColor.kGrayscale40,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),

              const SizedBox(height: 16),
              SizedBox(
                height: 50,
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => Navigator.of(context).pop(_code),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColor.kPrimary,
                    foregroundColor: AppColor.kWhite,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'Choisir cette couleur',
                    style: TextStyle(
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

  Widget _curseur(
    String libelle,
    double valeur,
    double min,
    double max,
    ValueChanged<double> onChanged,
  ) {
    return Row(
      children: [
        SizedBox(
          width: 68,
          child: Text(
            libelle,
            style: const TextStyle(
              fontFamily: kPolice,
              fontSize: 12.5,
              color: AppColor.kGrayscale40,
            ),
          ),
        ),
        Expanded(
          child: Slider(
            value: valeur.clamp(min, max),
            min: min,
            max: max,
            activeColor: AppColor.kPrimary,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

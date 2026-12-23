import 'package:saambiz/core/widgets/champ_a_completer.dart';
import 'package:saambiz/core/widgets/messages.dart';
import 'package:flutter/material.dart';
import 'package:saambiz/core/theme/police.dart';

import '../../../../core/routes/app_router.dart';
import '../../../../core/utils/telephone.dart';
import '../../../../core/widgets/bouton_indicatif.dart';
import '../../../../injection_container.dart';
import '../../../boutique/domain/usecases/creer_boutique.dart';
import '../../domain/entities/user.dart';
import '../../../categories/presentation/widgets/selecteur_categories.dart';
import '../widgets/mise_en_page_auth.dart';
import 'signup_kit.dart';

const List<String> kVilles = [
  'Dakar',
  'Thiès',
  'Saint-Louis',
  'Touba',
  'Mbour',
  'Ziguinchor',
  'Kaolack',
  'Rufisque',
  'Diourbel',
  'Autre',
];

/// Écran 4B : création de la boutique, juste après la vérification email.
/// L'utilisateur est déjà connecté à ce stade (connexion automatique après
/// validation du code), l'appel part donc avec son jeton.
///
/// Trois pages, une question par écran : le nom, les catégories, puis la
/// ville et le WhatsApp.
class CreerBoutiquePage extends StatefulWidget {
  final User? user;
  const CreerBoutiquePage({super.key, this.user});

  @override
  State<CreerBoutiquePage> createState() => _CreerBoutiquePageState();
}

class _CreerBoutiquePageState extends State<CreerBoutiquePage> {
  final _nomCtrl = TextEditingController();
  final _telCtrl = TextEditingController();
  final _paysTel = ValueNotifier<PaysTelephone>(senegal);
  String? _telError;
  // Slugs choisis (1 à 3) ; la liste vient du serveur, gérée dans le dashboard.
  List<String> _categories = const [];
  String? _categoriesError;
  String _ville = kVilles.first;

  bool _loading = false;
  String? _error;
  String? _nomError;

  /// 0 : nom · 1 : catégories · 2 : ville et WhatsApp.
  int _page = 0;

  String? _erreurNom(String nom) => nom.length < 2
      ? 'Donnez un nom à votre boutique.'
      : !RegExp(r'^\p{L}', unicode: true).hasMatch(nom)
      ? 'Le nom de la boutique doit commencer par une lettre.'
      : null;

  void _continuer() {
    FocusScope.of(context).unfocus();
    if (_page == 0) {
      setState(() => _nomError = _erreurNom(_nomCtrl.text.trim()));
      if (_nomError != null) return;
    }
    if (_page == 1) {
      setState(
        () => _categoriesError = _categories.isEmpty
            ? 'Choisissez au moins une catégorie.'
            : null,
      );
      if (_categoriesError != null) return;
    }
    if (_page < 2) {
      setState(() {
        _page++;
        _error = null;
      });
    } else {
      _creer();
    }
  }

  void _retour() {
    if (_loading) return;
    if (_page > 0) {
      setState(() => _page--);
    } else {
      Navigator.of(context).maybePop();
    }
  }

  @override
  void dispose() {
    _nomCtrl.dispose();
    _telCtrl.dispose();
    _paysTel.dispose();
    super.dispose();
  }

  Future<void> _creer() async {
    FocusScope.of(context).unfocus();
    final nom = _nomCtrl.text.trim();
    setState(() {
      _nomError = _erreurNom(nom);
      _categoriesError = _categories.isEmpty
          ? 'Choisissez au moins une catégorie.'
          : null;
      _telError = verifierTelephone(
        _telCtrl.text,
        _paysTel.value,
        obligatoire: false,
      );
    });
    // Le champ fautif peut être sur une page précédente du formulaire : son
    // message rouge s'affichait alors là-bas, hors de vue, et le bouton
    // semblait ne rien faire. On revient à la page qui le porte, et on dit
    // lequel.
    final manques = <(int, String)>[
      if (_nomError != null) (0, 'Nom de la boutique'),
      if (_categoriesError != null) (1, 'Catégories'),
      if (_telError != null) (2, 'WhatsApp'),
    ];
    if (manques.isNotEmpty) {
      setState(() => _page = manques.first.$1);
      afficherChampManquant(
        context,
        Champ.plusieurs([for (final m in manques) m.$2]),
      );
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    final result = await sl<CreerBoutique>()(
      nom: nom,
      // La description reste modifiable ensuite depuis « Ma boutique » : on ne
      // la demande pas ici pour garder la création en trois champs.
      description: 'Boutique à $_ville',
      localisation: _ville,
      telephone: telephoneInternational(_telCtrl.text, _paysTel.value),
      categories: _categories,
    );

    if (!mounted) return;

    result.fold(
      (failure) => setState(() {
        _error = failure.errorMessage;
        _loading = false;
      }),
      (boutique) {
        Navigator.of(context).pushNamedAndRemoveUntil(
          AppRouter.boutiquePreteRoute,
          (_) => false,
          arguments: {'user': widget.user, 'nomBoutique': boutique.nom},
        );
      },
    );
  }

  static const _titres = [
    ('Votre boutique', 'Le nom que verront vos clients.'),
    ('Ce que vous vendez', 'Choisissez de 1 à 3 catégories.'),
    ('Où vous trouver', 'Tout reste modifiable ensuite.'),
  ];

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _page == 0 && !_loading,
      onPopInvokedWithResult: (aQuitte, _) {
        if (!aQuitte) _retour();
      },
      child: SbPageAuth(
        etape: 5,
        vendeur: true,
        icone: const [
          Icons.storefront_outlined,
          Icons.category_outlined,
          Icons.location_on_outlined,
        ][_page],
        titre: _titres[_page].$1,
        sousTitre: _titres[_page].$2,
        onRetour: _retour,
        carte: [
          // Les trois temps de l'étape, nommés : « Page 1 sur 3 » sous
          // « Étape 5 sur 5 » faisait deux compteurs qui se contredisaient.
          Padding(
            padding: const EdgeInsets.only(bottom: 18),
            child: SousEtapesBoutique(courante: _page),
          ),
          SbErrorBanner(_error),
          if (_page == 0)
            SbField(
              obligatoire: true,
              label: 'Nom de la boutique',
              hint: 'Ex. Boutique Awa',
              icon: Icons.storefront_outlined,
              controller: _nomCtrl,
              errorText: _nomError,
              textInputAction: TextInputAction.done,
            ),
          // Gardé monté (caché) : le sélecteur charge la liste une seule fois
          // et retrouve le choix quand on revient sur cette page.
          Offstage(
            offstage: _page != 1,
            child: SelecteurCategories(
              erreur: _categoriesError,
              onChanged: (choix) => setState(() {
                _categories = choix;
                if (choix.isNotEmpty) _categoriesError = null;
              }),
            ),
          ),
          if (_page == 2) ...[
            _Dropdown(
              label: 'Ville',
              value: _ville,
              items: kVilles,
              icon: Icons.location_on_outlined,
              onChanged: (v) => setState(() => _ville = v),
            ),
            const SizedBox(height: 16),
            SbField(
              label: 'WhatsApp de la boutique (facultatif)',
              hint: _paysTel.value.exemple,
              icon: Icons.phone_outlined,
              prefixe: BoutonIndicatif(
                pays: _paysTel,
                onChange: () => setState(() {
                  _telCtrl.clear();
                  _telError = null;
                }),
              ),
              controller: _telCtrl,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.done,
              formatters: [FormatTelephone(_paysTel)],
              errorText: _telError,
            ),
          ],
          const SizedBox(height: 22),
          SbPrimaryButton(
            label: _page < 2 ? 'Continuer' : 'Créer ma boutique',
            icon: Icons.arrow_forward_rounded,
            loading: _loading,
            onPressed: _continuer,
          ),
        ],
      ),
    );
  }
}

class _Dropdown extends StatelessWidget {
  final String label;
  final String value;
  final List<String> items;
  final IconData icon;
  final ValueChanged<String> onChanged;

  const _Dropdown({
    required this.label,
    required this.value,
    required this.items,
    required this.icon,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LibelleChamp(label, obligatoire: true),
        DropdownButtonFormField<String>(
          initialValue: value,
          isExpanded: true,
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            color: Sb.textMid,
          ),
          style: const TextStyle(
            fontFamily: kPolice,
            fontSize: 15,
            color: Sb.text,
          ),
          decoration: InputDecoration(
            filled: true,
            fillColor: Sb.surface,
            isDense: true,
            prefixIcon: Icon(icon, size: 20, color: Sb.navy),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 16,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Sb.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(color: Sb.navy, width: 1.5),
            ),
          ),
          items: items
              .map((e) => DropdownMenuItem(value: e, child: Text(e)))
              .toList(),
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ],
    );
  }
}

/// Les trois temps de l'étape « Votre boutique » : Nom, Catégories,
/// Adresse. Fait : rond marine coché ; en cours : rond or ; à venir : rond
/// clair, comme les segments de la barre d'étapes.
class SousEtapesBoutique extends StatelessWidget {
  final int courante;
  const SousEtapesBoutique({super.key, required this.courante});

  static const noms = ['Nom', 'Catégories', 'Adresse'];

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '${noms[courante]}, ${courante + 1} sur ${noms.length}',
      excludeSemantics: true,
      child: Row(
        children: [
          for (var i = 0; i < noms.length; i++) ...[
            if (i > 0)
              Expanded(
                child: Container(
                  height: 1.5,
                  margin: const EdgeInsets.symmetric(horizontal: 6),
                  color: i <= courante ? Sb.navy : Sb.border,
                ),
              ),
            _SousEtape(
              numero: i + 1,
              nom: noms[i],
              faite: i < courante,
              enCours: i == courante,
            ),
          ],
        ],
      ),
    );
  }
}

class _SousEtape extends StatelessWidget {
  final int numero;
  final String nom;
  final bool faite;
  final bool enCours;
  const _SousEtape({
    required this.numero,
    required this.nom,
    required this.faite,
    required this.enCours,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: faite
                ? Sb.navy
                : enCours
                ? Sb.gold
                : Sb.white,
            border: faite || enCours ? null : Border.all(color: Sb.border),
          ),
          child: faite
              ? const Icon(Icons.check_rounded, size: 14, color: Sb.white)
              : Text(
                  '$numero',
                  style: TextStyle(
                    fontFamily: kPolice,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: enCours ? Sb.navy : Sb.textLight,
                  ),
                ),
        ),
        const SizedBox(width: 6),
        Text(
          nom,
          style: TextStyle(
            fontFamily: kPolice,
            fontSize: 12.5,
            fontWeight: enCours ? FontWeight.w800 : FontWeight.w600,
            color: enCours || faite ? Sb.navy : Sb.textLight,
          ),
        ),
      ],
    );
  }
}

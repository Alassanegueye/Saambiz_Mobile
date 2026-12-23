import 'package:dio/dio.dart';
import 'package:saambiz/core/widgets/image_reseau.dart';
import 'package:flutter/material.dart';
import 'package:saambiz/core/theme/police.dart';

import '../../../../core/theme/app_color.dart';
import '../../../../core/widgets/ui_kit.dart';
import '../../../../core/widgets/degrade_fond.dart';
import '../../../../injection_container.dart';
import '../../../categories/data/categorie.dart';
import '../../../categories/presentation/icones_categories.dart';
import '../../../categories/presentation/pages/categorie_boutiques_page.dart';
import '../../data/catalogue_remote_datasource.dart';
import '../../data/produit_catalogue.dart';
import '../widgets/bouton_panier.dart';
import 'boutique_publique_page.dart';
import '../widgets/produit_card.dart';
import '../../../../core/widgets/page_vendeur.dart';
import '../../../../core/utils/remplir_ecran.dart';

/// Liste de produits : une catégorie, une recherche ou les promotions.
/// Tri en un geste (récents, populaires, prix), défilement infini.
///
/// Le champ cherche dans ce que la page montre : les produits de la
/// catégorie quand il y en a une ; sinon (recherche lancée depuis
/// l'accueil) les produits ET les boutiques, ces dernières en bandeau.
class ProduitsPage extends StatefulWidget {
  final String titre;

  /// Catégorie (pour ses produits et le lien vers ses boutiques).
  final Categorie? categorie;
  final String? recherche;
  final bool promotions;

  const ProduitsPage({
    super.key,
    required this.titre,
    this.categorie,
    this.recherche,
    this.promotions = false,
  });

  @override
  State<ProduitsPage> createState() => _ProduitsPageState();
}

class _ProduitsPageState extends State<ProduitsPage> {
  static const _tris = [
    ('recents', 'Récents', Icons.schedule_rounded),
    ('populaires', 'Populaires', Icons.local_fire_department_outlined),
    ('prix_asc', 'Prix ↑', null),
    ('prix_desc', 'Prix ↓', null),
  ];

  final _ds = CatalogueRemoteDataSource(sl<Dio>());
  final _scroll = ScrollController();
  late final _rechercheCtrl = TextEditingController(
    text: widget.recherche ?? '',
  );

  final List<ProduitCatalogue> _produits = [];
  List<Map<String, dynamic>> _boutiques = const [];
  late String _tri = widget.promotions ? 'promos' : 'recents';
  late String _recherche = widget.recherche ?? '';
  int _page = 1;
  int _pages = 1;
  int _total = 0;
  bool _chargement = true;
  bool _suite = false;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 400) {
        _chargerSuite();
      }
    });
    _charger();
  }

  @override
  void dispose() {
    _scroll.dispose();
    _rechercheCtrl.dispose();
    super.dispose();
  }

  Future<PageProduits> _requete(int page) => _ds.produits(
    categorie: widget.categorie?.slug,
    recherche: _recherche,
    promo: widget.promotions,
    tri: _tri,
    page: page,
  );

  /// Recherche générale : ni catégorie ni promotions.
  bool get _rechercheGenerale => widget.categorie == null && !widget.promotions;

  Future<List<Map<String, dynamic>>> _chercherBoutiques() async {
    if (!_rechercheGenerale || _recherche.trim().isEmpty) return const [];
    try {
      return await _ds.rechercherBoutiques(_recherche);
    } catch (_) {
      return const []; // Les produits restent affichés.
    }
  }

  Future<void> _charger() async {
    setState(() {
      _chargement = true;
      _erreur = null;
    });
    try {
      final (res, boutiques) = await (_requete(1), _chercherBoutiques()).wait;
      if (!mounted) return;
      setState(() {
        _boutiques = boutiques;
        _produits
          ..clear()
          ..addAll(res.produits);
        _page = 1;
        _pages = res.pages;
        _total = res.total;
        _chargement = false;
      });
      // Dix fiches ne débordent pas toujours de l'écran : sans cela, la
      // grille s'arrêtait là, sans geste possible pour charger la suite.
      remplirEcran(_scroll, _chargerSuite);
    } catch (_) {
      if (mounted) {
        setState(() {
          _erreur =
              'Impossible de charger les produits. Vérifiez votre connexion.';
          _chargement = false;
        });
      }
    }
  }

  Future<void> _chargerSuite() async {
    if (_suite || _chargement || _page >= _pages) return;
    setState(() => _suite = true);
    try {
      final res = await _requete(_page + 1);
      if (!mounted) return;
      setState(() {
        _produits.addAll(res.produits);
        _page += 1;
      });
      remplirEcran(_scroll, _chargerSuite);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _suite = false);
    }
  }

  void _trier(String tri) {
    if (tri == _tri) return;
    setState(() => _tri = tri);
    _charger();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.categorie;
    return ScaffoldMarine(
      backgroundColor: AppColor.kBackground,
      // Un seul bloc bleu : titre, panier et recherche y sont posés
      // directement, sans barre distincte ni bande blanche dessous.
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            if (c != null || widget.promotions) ...[
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColor.kWhite.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  c != null
                      ? iconeCategorie(c.icone)
                      : Icons.local_offer_outlined,
                  size: 19,
                  color: widget.promotions
                      ? AppColor.kSecondary
                      : AppColor.kWhite,
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(
              child: Text(
                widget.titre,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        actions: const [
          BoutonPanier(couleur: AppColor.kWhite),
          SizedBox(width: 6),
        ],
        bottom: widget.promotions
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(64),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: ChampRecherche(
                    controleur: _rechercheCtrl,
                    surFondClair: true,
                    indication: c != null
                        ? 'Rechercher dans ${c.nom}'
                        : 'Rechercher un produit, une boutique',
                    onSubmitted: (v) {
                      _recherche = v;
                      _charger();
                    },
                  ),
                ),
              ),
      ),
      body: FondDegradeSubtil(
        child: RefreshIndicator(
          color: AppColor.kPrimary,
          onRefresh: _charger,
          child: CustomScrollView(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(child: _barreOutils()),
              ..._contenu(),
              SliverToBoxAdapter(
                child: _suite
                    ? const Padding(
                        padding: EdgeInsets.all(20),
                        child: Center(
                          child: CircularProgressIndicator(
                            color: AppColor.kPrimary,
                            strokeWidth: 2,
                          ),
                        ),
                      )
                    : const SizedBox(height: 24),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _barreOutils() {
    final c = widget.categorie;
    // Les filtres sur le fond de la feuille, sans bande blanche : rien ne
    // sépare l'en-tête de la liste.
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                if (widget.promotions)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: PuceFiltre(
                      libelle: 'Fin la plus proche',
                      icone: Icons.timer_outlined,
                      active: _tri == 'promos',
                      onTap: () => _trier('promos'),
                    ),
                  ),
                for (final t in _tris)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: PuceFiltre(
                      libelle: t.$2,
                      icone: t.$3,
                      active: _tri == t.$1,
                      onTap: () => _trier(t.$1),
                    ),
                  ),
                // Une catégorie, c'est aussi des boutiques.
                if (c != null)
                  PuceFiltre(
                    libelle: 'Voir les boutiques',
                    icone: Icons.storefront_outlined,
                    active: false,
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => CategorieBoutiquesPage(categorie: c),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _contenu() {
    if (_chargement) {
      return const [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: 80),
            child: Center(
              child: CircularProgressIndicator(
                color: AppColor.kPrimary,
                strokeWidth: 2.5,
              ),
            ),
          ),
        ),
      ];
    }
    if (_erreur != null) {
      return [
        SliverToBoxAdapter(
          child: EtatVide(
            icone: Icons.wifi_off_rounded,
            titre: 'Oups',
            message: _erreur,
            action: 'Réessayer',
            onAction: _charger,
          ),
        ),
      ];
    }
    if (_produits.isEmpty && _boutiques.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: EtatVide(
            icone: widget.promotions
                ? Icons.local_offer_outlined
                : Icons.inventory_2_outlined,
            titre: widget.promotions
                ? 'Pas de promotion en ce moment'
                : _recherche.isNotEmpty
                ? 'Aucun résultat pour « $_recherche »'
                : 'Bientôt des produits ici',
            message: widget.promotions
                ? 'Revenez vite : les vendeurs lancent régulièrement de nouvelles offres.'
                : _recherche.isNotEmpty
                ? 'Essayez un autre mot, plus court ou plus général.'
                : 'Les vendeurs de cette catégorie ajoutent leurs produits. Revenez très vite !',
          ),
        ),
      ];
    }
    // Les lignes que cette liste réserve sous le nom : calculées une fois,
    // données à la grille ET aux cartes, qui doivent s'accorder au pixel
    // près.
    final lignes = LignesCarteProduit.pour(_produits);
    return [
      if (_boutiques.isNotEmpty) ..._bandeauBoutiques(),
      if (_produits.isNotEmpty && _boutiques.isNotEmpty)
        const SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.fromLTRB(16, 18, 16, 0),
            child: Text('Produits', style: _styleTitreSection),
          ),
        ),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
        sliver: SliverGrid(
          gridDelegate: grilleProduits(context, lignes: lignes),
          delegate: SliverChildBuilderDelegate(
            (_, i) => ProduitCard(
              produit: _produits[i],
              avecAjout: true,
              lignes: lignes,
            ),
            childCount: _produits.length,
          ),
        ),
      ),
    ];
  }

  static const _styleTitreSection = TextStyle(
    fontFamily: kPolice,
    fontSize: 15,
    fontWeight: FontWeight.w700,
    color: AppColor.kGrayscaleDark100,
  );

  /// Boutiques trouvées, en bandeau horizontal au-dessus des produits.
  List<Widget> _bandeauBoutiques() => [
    const SliverToBoxAdapter(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 10),
        child: Text('Boutiques', style: _styleTitreSection),
      ),
    ),
    SliverToBoxAdapter(
      child: SizedBox(
        height: 118,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: _boutiques.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, i) => _CarteBoutique(donnees: _boutiques[i]),
        ),
      ),
    ),
  ];
}

/// Boutique trouvée par la recherche : logo, nom, ville.
class _CarteBoutique extends StatelessWidget {
  final Map<String, dynamic> donnees;
  const _CarteBoutique({required this.donnees});

  @override
  Widget build(BuildContext context) {
    final id = donnees['id']?.toString();
    final logo = donnees['logo']?.toString();
    final lieu = (donnees['ville'] ?? donnees['localisation'] ?? '').toString();
    return Material(
      color: AppColor.kWhite,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColor.kLine),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: id == null
            ? null
            : () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => BoutiquePubliquePage(
                    boutiqueId: id,
                    apercu: BoutiqueResume.fromJson(donnees),
                  ),
                ),
              ),
        child: SizedBox(
          width: 132,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: logo != null && logo.isNotEmpty
                        ? ImageReseau(
                            logo,
                            largeurServeur: 120,
                            fit: BoxFit.cover,
                            repli: const PastilleIcone(
                              Icons.storefront_outlined,
                            ),
                          )
                        : const PastilleIcone(Icons.storefront_outlined),
                  ),
                ),
                const Spacer(),
                Text(
                  donnees['nom']?.toString() ?? 'Boutique',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: kPolice,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColor.kGrayscaleDark100,
                  ),
                ),
                if (lieu.isNotEmpty)
                  Text(
                    lieu,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: texteDiscret(11.5),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

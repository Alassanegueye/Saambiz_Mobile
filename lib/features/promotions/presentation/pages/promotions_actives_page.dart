import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/app_color.dart';
import '../../../../core/theme/police.dart';
import '../../../../core/utils/dates.dart';
import '../../../../core/widgets/empty_state.dart';
import '../../../../core/widgets/image_produit.dart';
import '../../../../core/widgets/messages.dart';
import '../../../../core/widgets/page_vendeur.dart';
import '../../../../injection_container.dart';
import '../../../catalogue/data/catalogue_remote_datasource.dart';
import '../../../catalogue/presentation/pages/produit_detail_page.dart';
import '../../../catalogue/presentation/widgets/produit_card.dart'
    show formaterPrix;
import '../../data/models/promotion_model.dart';
import '../filtres_promotions.dart';
import '../widgets/feuille_filtres_promotions.dart';
import '../bloc/promotions_bloc.dart';
import '../bloc/promotions_event.dart';
import '../bloc/promotions_state.dart';

/// Ce qu'il reste d'une promotion, en mots : « Dernières heures », « Plus
/// qu'un jour », « Plus que 3 jours », puis la date au-delà d'un mois.
/// Nul pour une promotion sans fin ou déjà terminée.
String? libelleFinPromo(DateTime? fin, {DateTime? maintenant}) {
  if (fin == null) return null;
  final reste = fin.difference(maintenant ?? DateTime.now());
  if (reste.isNegative) return null;
  if (reste.inHours < 24) return 'Dernières heures';
  final jours = reste.inDays;
  if (jours <= 1) return 'Plus qu’un jour';
  if (jours <= 30) return 'Plus que $jours jours';
  return 'Jusqu’au ${dateCourte.format(fin)}';
}

/// Promotions actives, publiques (GET /promotions/actives) : la photo et la
/// remise du produit, son prix promo et son prix barré, ce qu'il reste de
/// temps. Celles qui finissent le plus tôt d'abord ; le toucher ouvre le
/// produit.
class PromotionsActivesPage extends StatelessWidget {
  const PromotionsActivesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => sl<PromotionsBloc>()..add(LoadPromotionsActives()),
      child: const _PromotionsActivesView(),
    );
  }
}

class _PromotionsActivesView extends StatefulWidget {
  const _PromotionsActivesView();

  @override
  State<_PromotionsActivesView> createState() => _PromotionsActivesViewState();
}

class _PromotionsActivesViewState extends State<_PromotionsActivesView> {
  final TextEditingController _recherche = TextEditingController();

  /// Les réglages en cours. Ils vivent ici, et non dans le bloc : la liste
  /// reçue ne bouge pas, seule sa présentation change — recharger le serveur
  /// pour trier n'aurait aucun sens.
  FiltresPromotions _filtres = const FiltresPromotions();

  @override
  void dispose() {
    _recherche.dispose();
    super.dispose();
  }

  void _toutEffacer() {
    _recherche.clear();
    setState(() => _filtres = const FiltresPromotions());
  }

  Future<void> _ouvrirFiltres(List<PromotionModel> toutes) async {
    final choisis = await showModalBottomSheet<FiltresPromotions>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FeuilleFiltresPromotions(
        filtres: _filtres,
        // La feuille annonce le résultat avant de se fermer : elle compte
        // sur la liste complète, avec les réglages qu'on est en train de
        // toucher.
        compter: (reglages) => appliquerFiltres(toutes, reglages).length,
      ),
    );
    if (choisis != null && mounted) setState(() => _filtres = choisis);
  }

  @override
  Widget build(BuildContext context) {
    // Même gabarit que Boutiques, Commandes ou Favoris : en-tête bleu, contenu
    // sur une carte aux coins arrondis.
    return PageVendeur(
      titre: 'Promotions',
      sousTitre: 'Les bons plans du moment',
      corps: BlocConsumer<PromotionsBloc, PromotionsState>(
        listener: (context, state) {
          if (state is PromotionsError) {
            afficherErreur(context, state.message);
          }
        },
        builder: (context, state) {
          if (state is PromotionsLoading || state is PromotionsInitial) {
            return const Center(
              child: CircularProgressIndicator(color: AppColor.kPrimary),
            );
          }
          if (state is! PromotionsLoaded) return const SizedBox.shrink();

          // Sans réglage, `appliquerFiltres` fait ce que cet écran faisait
          // déjà : écarter les promotions terminées, les plus pressées
          // d'abord. C'est la liste de référence — celle qu'on compte, et
          // celle dont le vide veut dire « aucune promotion en ce moment ».
          final actives = appliquerFiltres(
            state.promotions,
            const FiltresPromotions(),
          );

          if (actives.isEmpty) {
            return const EmptyState(
              icon: Icons.local_offer_outlined,
              title: 'Aucune promotion en ce moment',
              subtitle: 'Revenez bientôt : les boutiques en lancent souvent.',
            );
          }

          final visibles = appliquerFiltres(state.promotions, _filtres);

          return Column(
            children: [
              _enTete(
                toutes: state.promotions,
                total: actives.length,
                affichees: visibles.length,
              ),
              Expanded(
                child: visibles.isEmpty
                    ? EmptyState(
                        icon: Icons.search_off_rounded,
                        title: 'Aucune promotion ne correspond',
                        subtitle:
                            'Élargissez vos filtres ou changez votre recherche.',
                        actionLabel: 'Tout effacer',
                        onAction: _toutEffacer,
                      )
                    : RefreshIndicator(
                        color: AppColor.kPrimary,
                        onRefresh: () async => context
                            .read<PromotionsBloc>()
                            .add(LoadPromotionsActives()),
                        child: ListView.separated(
                          padding: EdgeInsets.fromLTRB(
                            16,
                            12,
                            16,
                            16 + MediaQuery.paddingOf(context).bottom,
                          ),
                          itemCount: visibles.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 12),
                          itemBuilder: (context, i) =>
                              _CartePromotion(promotion: visibles[i]),
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// La recherche, les puces de filtre, et — seulement quand un réglage est
  /// posé — ce qu'il reste à l'écran sur le total.
  Widget _enTete({
    required List<PromotionModel> toutes,
    required int total,
    required int affichees,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _barreRecherche(),
          const SizedBox(height: 10),
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              children: [
                PuceFiltre(
                  libelle: _filtres.tri.libelle,
                  icone: Icons.swap_vert_rounded,
                  choisie: _filtres.tri != TriPromotions.finProche,
                  onTap: () => _ouvrirFiltres(toutes),
                ),
                const SizedBox(width: 8),
                PuceFiltre(
                  libelle: _filtres.remiseMin > 0
                      ? libellePalierRemise(_filtres.remiseMin)
                      : 'Réduction',
                  choisie: _filtres.remiseMin > 0,
                  onTap: () => _ouvrirFiltres(toutes),
                ),
                const SizedBox(width: 8),
                PuceFiltre(
                  libelle: _filtres.libellePrix ?? 'Prix',
                  choisie: _filtres.libellePrix != null,
                  onTap: () => _ouvrirFiltres(toutes),
                ),
                const SizedBox(width: 8),
                PuceFiltre(
                  libelle: _filtres.fin == FinPromotions.peuImporte
                      ? 'Fin'
                      : _filtres.fin.libelle,
                  choisie: _filtres.fin != FinPromotions.peuImporte,
                  onTap: () => _ouvrirFiltres(toutes),
                ),
              ],
            ),
          ),
          if (_filtres.actif)
            Padding(
              padding: const EdgeInsets.only(top: 12, left: 4, right: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      affichees <= 1
                          ? '$affichees promotion sur $total'
                          : '$affichees promotions sur $total',
                      style: const TextStyle(
                        fontFamily: kPolice,
                        fontSize: 12.5,
                        color: AppColor.kGrayscale40,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: _toutEffacer,
                    borderRadius: BorderRadius.circular(8),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      child: Text(
                        'Tout effacer',
                        style: TextStyle(
                          fontFamily: kPolice,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColor.kPrimary,
                        ),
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

  Widget _barreRecherche() {
    return TextField(
      controller: _recherche,
      textInputAction: TextInputAction.search,
      onChanged: (texte) =>
          setState(() => _filtres = _filtres.copyWith(recherche: texte)),
      style: const TextStyle(
        fontFamily: kPolice,
        fontSize: 13.5,
        color: AppColor.kGrayscaleDark100,
      ),
      decoration: InputDecoration(
        hintText: 'Rechercher un produit…',
        hintStyle: const TextStyle(
          fontFamily: kPolice,
          fontSize: 13,
          color: AppColor.kGrayscale30,
        ),
        prefixIcon: const Icon(
          Icons.search_rounded,
          color: AppColor.kPrimary,
          size: 21,
        ),
        suffixIcon: _filtres.recherche.isEmpty
            ? null
            : IconButton(
                icon: const Icon(
                  Icons.close_rounded,
                  size: 19,
                  color: AppColor.kGrayscale40,
                ),
                onPressed: () {
                  _recherche.clear();
                  setState(() => _filtres = _filtres.copyWith(recherche: ''));
                },
              ),
        filled: true,
        fillColor: AppColor.kWhite,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColor.kLine),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColor.kPrimary),
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColor.kLine),
        ),
      ),
    );
  }
}

/// Une promotion : photo et remise, nom de l'offre et du produit, prix
/// promo et prix barré, temps restant. Le toucher ouvre le produit.
class _CartePromotion extends StatefulWidget {
  final PromotionModel promotion;
  const _CartePromotion({required this.promotion});

  @override
  State<_CartePromotion> createState() => _CartePromotionState();
}

class _CartePromotionState extends State<_CartePromotion> {
  bool _ouverture = false;

  Future<void> _ouvrir() async {
    final id = widget.promotion.produitId;
    if (id.isEmpty || _ouverture) return;
    setState(() => _ouverture = true);
    try {
      final detail = await CatalogueRemoteDataSource(sl<Dio>()).detail(id);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ProduitDetailPage(produit: detail.produit),
        ),
      );
    } catch (_) {
      if (mounted) {
        afficherInfo(context, 'Ce produit n’est plus disponible.');
      }
    } finally {
      if (mounted) setState(() => _ouverture = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.promotion;
    final remise = p.remise;
    final fin = libelleFinPromo(p.dateFin);
    final derniere = fin == 'Dernières heures' || fin == 'Plus qu’un jour';

    return Material(
      color: AppColor.kWhite,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: _ouvrir,
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColor.kLine),
          ),
          child: Row(
            children: [
              // Photo, remise en pastille dorée dans l'angle.
              ImageProduit(
                p.produitImage,
                cote: 92,
                largeurServeur: 240,
                superpositions: [
                  if (remise != null)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColor.kSecondary,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '-$remise %',
                          style: const TextStyle(
                            fontFamily: kPolice,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: AppColor.kPrimary,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.titre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: kPolice,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColor.kGrayscaleDark100,
                      ),
                    ),
                    if ((p.produitNom ?? '').isNotEmpty)
                      Text(
                        p.produitNom!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: kPolice,
                          fontSize: 12.5,
                          color: AppColor.kGrayscale40,
                        ),
                      ),
                    const SizedBox(height: 6),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.end,
                      spacing: 6,
                      children: [
                        Text(
                          formaterPrix(p.prixPromo),
                          style: const TextStyle(
                            fontFamily: kPolice,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppColor.kPrimary,
                          ),
                        ),
                        if (remise != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 1),
                            child: Text(
                              formaterPrix(p.produitPrix!),
                              style: const TextStyle(
                                fontFamily: kPolice,
                                fontSize: 12,
                                color: AppColor.kGrayscale30,
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (fin != null) ...[
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: derniere
                              ? AppColor.kSecondaryLight
                              : AppColor.kPrimaryLight,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.timer_outlined,
                              size: 13,
                              color: derniere
                                  ? AppColor.kSecondaryDark
                                  : AppColor.kPrimary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              fin,
                              style: TextStyle(
                                fontFamily: kPolice,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: derniere
                                    ? AppColor.kSecondaryDark
                                    : AppColor.kPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 4),
              _ouverture
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(
                      Icons.chevron_right_rounded,
                      color: AppColor.kGrayscale30,
                    ),
            ],
          ),
        ),
      ),
    );
  }
}

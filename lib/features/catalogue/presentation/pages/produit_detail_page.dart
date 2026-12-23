import 'package:saambiz/core/widgets/champ_a_completer.dart';
import 'package:saambiz/core/widgets/messages.dart';
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:saambiz/core/widgets/image_produit.dart';
import 'package:saambiz/core/widgets/image_reseau.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:saambiz/core/widgets/logo_boutique.dart';
import 'package:saambiz/core/widgets/prix_en_devises.dart';
import 'package:saambiz/core/theme/police.dart';

import '../../../../core/theme/app_color.dart';
import '../../../../core/theme/app_dimensions.dart';
import '../../../../core/utils/texte.dart';
import '../../../../core/utils/url_externe.dart';
import '../../../../features/categories/data/nuancier.dart';
import '../../../../core/widgets/ui_kit.dart';
import '../../../../core/widgets/degrade_fond.dart';
import '../../../../injection_container.dart';
import '../../data/catalogue_remote_datasource.dart';
import '../../data/produit_catalogue.dart';
import '../../data/variante_produit.dart';
import '../../../signalements/presentation/ouvrir_signalement.dart';
import '../../../avis/presentation/feuille_avis.dart';
import '../widgets/bouton_panier.dart';
import '../widgets/compte_a_rebours.dart';
import '../widgets/produit_card.dart';
import 'boutique_publique_page.dart';

/// Fiche d'un produit : galerie, prix et promotion (compte à rebours),
/// options à choisir (taille, parfum…), quantité, caractéristiques,
/// boutique, produits similaires, barre d'achat fixe.
class ProduitDetailPage extends StatefulWidget {
  final ProduitCatalogue produit;
  const ProduitDetailPage({super.key, required this.produit});

  @override
  State<ProduitDetailPage> createState() => _ProduitDetailPageState();
}

class _ProduitDetailPageState extends State<ProduitDetailPage> {
  final _galerie = PageController();
  int _page = 0;

  /// La photo a défilé : la barre devient blanche et prend le nom du
  /// produit.
  final _defilement = ScrollController();
  bool _replie = false;

  late ProduitCatalogue p = widget.produit;
  List<ProduitCatalogue> _similaires = [];
  bool _similairesEnCours = true;

  /// Options choisies : { libellé: valeur }.
  final Map<String, String> _choix = {};
  bool _choixManquant = false;
  int _quantite = 1;

  /// La déclinaison que le choix du client vise, ou `null` tant qu'il n'a pas
  /// assez choisi (ou si le produit n'est pas décliné).
  VarianteProduit? get _variante => p.varianteDe(_choix);

  /// Le stock qui compte : celui de la déclinaison choisie quand il y en a
  /// une, sinon le total du produit. Sans cela, la fiche laisserait prendre
  /// cinq XL parce que le produit en a quarante, toutes tailles confondues.
  int get _stockEffectif => _variante?.quantite ?? p.stock;

  int get _quantiteMax => _stockEffectif > 0 ? _stockEffectif : 99;

  /// Le client a-t-il choisi une déclinaison épuisée ?
  bool get _declinaisonEpuisee => _variante != null && _variante!.quantite <= 0;

  @override
  void initState() {
    super.initState();
    _defilement.addListener(() {
      final replie = _defilement.offset > 260;
      if (replie != _replie) setState(() => _replie = replie);
    });
    _charger();
  }

  @override
  void dispose() {
    _galerie.dispose();
    _defilement.dispose();
    super.dispose();
  }

  /// Fiche complète (galerie, prix à jour) et similaires. La carte ouverte
  /// reste affichée pendant le chargement.
  Future<void> _charger() async {
    final source = CatalogueRemoteDataSource(sl<Dio>());

    // La vue est comptée par le serveur à cette lecture de la fiche. Un
    // second appel (POST /acheteurs/produit/:id/vue) la comptait en double.
    try {
      final res = await source.detail(widget.produit.id);
      if (!mounted) return;
      setState(() {
        p = res.produit;
        _similaires = res.similaires;
        _similairesEnCours = false;
      });
    } catch (_) {
      if (mounted) setState(() => _similairesEnCours = false);
    }
  }

  bool get _optionsCompletes =>
      p.options.every((o) => _choix.containsKey(o.libelle));

  /// Repère de chaque option dans la page, pour y ramener l'acheteur quand
  /// son choix manque. Une clé par libellé, gardée d'un passage à l'autre :
  /// une clé recréée à chaque image ne désignerait plus rien.
  final Map<String, GlobalKey> _clesOptions = {};
  GlobalKey _cleOption(String libelle) =>
      _clesOptions.putIfAbsent(libelle, () => GlobalKey());

  Future<void> _ajouter() async {
    if (!_optionsCompletes) {
      setState(() => _choixManquant = true);
      final manquantes = p.options
          .where((o) => !_choix.containsKey(o.libelle))
          .toList();
      // Le nom de l'option d'abord, puis le geste — et l'écran remonte
      // jusqu'à la première qui manque, qu'elle soit visible ou non.
      await signalerChamp(
        context,
        Champ.choixPlusieurs([for (final o in manquantes) o.libelle]),
        cle: _cleOption(manquantes.first.libelle),
        titre: manquantes.length > 1 ? 'Des choix à faire' : 'Un choix à faire',
      );
      return;
    }
    // Le serveur refuserait de toute façon, mais au PAIEMENT — le client
    // aurait alors déjà choisi sa livraison et saisi son adresse. On le dit
    // ici, pendant qu'il peut encore prendre une autre taille.
    if (_declinaisonEpuisee) {
      afficherChampManquant(
        context,
        'Plus de stock en ${_variante!.libelle}. Choisissez autre chose.',
        titre: 'Un choix à changer',
      );
      return;
    }
    await ajouterAuPanier(
      context,
      p,
      quantite: _quantite,
      options: Map.of(_choix),
    );
  }

  Future<void> _whatsapp() async {
    final tel = (p.boutique?.telephone ?? '').replaceAll(RegExp(r'\D'), '');
    if (tel.isEmpty) {
      afficherInfo(
        context,
        'Cette boutique n\'a pas indiqué de numéro WhatsApp.',
      );
      return;
    }
    final numero = tel.length == 9 ? '221$tel' : tel;
    final texte = Uri.encodeComponent(
      'Bonjour, je suis intéressé(e) par « ${p.nom} » vu sur SaamBiz.',
    );
    final ok = await UrlExterne.lancer('https://wa.me/$numero?text=$texte');
    if (!ok && mounted) {
      afficherErreur(
        context,
        'WhatsApp n\'est pas disponible sur cet appareil.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final haut = MediaQuery.paddingOf(context).top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark.copyWith(
        statusBarColor: Colors.transparent,
      ),
      child: Scaffold(
        backgroundColor: AppColor.kBackground,
        body: Stack(
          children: [
            FondDegradeSubtil(
              child: RefreshIndicator(
                color: AppColor.kPrimary,
                edgeOffset: haut + 56,
                onRefresh: _charger,
                child: ListView(
                  // Les champs voisins restent montés : sans eux, le défilement vers
                  // un champ à compléter ne trouverait rien (voir montrerChamp).
                  cacheExtent: kMargeChampsFormulaire,
                  controller: _defilement,
                  padding: const EdgeInsets.only(bottom: 20),
                  children: [
                    _blocGalerie(haut),
                    _blocPrincipal(),
                    if (p.caracteristiques.isNotEmpty) _blocCaracteristiques(),
                    if (p.description.trim().isNotEmpty) _blocDescription(),
                    if (p.boutique != null) _blocBoutique(),
                    _blocSimilaires(),
                  ],
                ),
              ),
            ),
            // Barre flottante : retour, panier, signaler, posés sur la
            // photo ; blanche et titrée du nom du produit une fois la photo
            // passée.
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                decoration: BoxDecoration(
                  color: _replie ? AppColor.kWhite : Colors.transparent,
                  boxShadow: _replie ? AppDim.ombreCarte : null,
                ),
                padding: EdgeInsets.fromLTRB(12, haut + 6, 12, 8),
                child: Row(
                  children: [
                    if (Navigator.of(context).canPop())
                      _Pastille(
                        child: IconButton(
                          tooltip: 'Retour',
                          onPressed: () => Navigator.of(context).maybePop(),
                          icon: const Icon(
                            Icons.arrow_back_ios_new_rounded,
                            size: 18,
                            color: AppColor.kPrimary,
                          ),
                        ),
                      ),
                    Expanded(
                      child: AnimatedOpacity(
                        opacity: _replie ? 1 : 0,
                        duration: const Duration(milliseconds: 180),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text(
                            p.nom,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: kPolice,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: AppColor.kGrayscaleDark100,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const _Pastille(child: BoutonPanier()),
                    const SizedBox(width: 8),
                    _Pastille(
                      child: MenuSignaler(
                        type: 'produit',
                        cibleId: widget.produit.id,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: _barreAchat(),
      ),
    );
  }

  // Galerie : pleine largeur, jusque sous la barre d'état ; la photo
  // commence sous les boutons flottants.
  Widget _blocGalerie(double haut) {
    final images = p.visuels;
    return Container(
      height: 340 + haut,
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        color: AppColor.kWhite,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Stack(
        children: [
          if (images.isEmpty)
            Padding(
              padding: EdgeInsets.only(top: haut + 40),
              child: const Center(
                child: Icon(
                  Icons.image_outlined,
                  size: 56,
                  color: AppColor.kGrayscale30,
                ),
              ),
            )
          else
            PageView.builder(
              controller: _galerie,
              itemCount: images.length,
              onPageChanged: (i) => setState(() => _page = i),
              // Le carré de la vignette, en grand : le client retrouve
              // exactement le cadrage qui l'a fait ouvrir la fiche.
              itemBuilder: (_, i) => Padding(
                padding: EdgeInsets.fromLTRB(20, haut + 60, 20, 28),
                child: Center(child: ImageProduit(images[i])),
              ),
            ),
          if (images.length > 1)
            Positioned(
              bottom: 12,
              left: 0,
              right: 0,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(images.length, (i) {
                  final actif = i == _page;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: actif ? 20 : 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: actif ? AppColor.kPrimary : AppColor.kLine,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  );
                }),
              ),
            ),
        ],
      ),
    );
  }

  // Nom, prix, promotion, options, quantité
  Widget _blocPrincipal() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(16),
      decoration: decorationCarte(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  p.nom,
                  style: const TextStyle(
                    fontFamily: kPolice,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    color: AppColor.kGrayscaleDark100,
                    height: 1.3,
                  ),
                ),
              ),
              if (p.remise > 0) ...[
                const SizedBox(width: 10),
                PastilleReduction(pourcentage: p.remise, taille: 15),
              ],
            ],
          ),
          // La note de l'ARTICLE, pas celle de la boutique : c'est elle qui
          // décide de l'achat, et c'est elle qu'on cherche avant de payer.
          // Toujours cliquable, même sans avis : c'est aussi par là qu'on
          // donne le sien.
          const SizedBox(height: 8),
          _NoteProduit(
            note: p.note,
            nombreAvis: p.nombreAvis,
            onTap: () => ouvrirAvisProduit(
              context,
              produitId: p.id,
              nomProduit: p.nom,
              boutiqueId: p.boutique?.id,
            ),
          ),
          if (p.enRupture) ...[
            const SizedBox(height: 10),
            const BadgeRupture(),
          ],
          const SizedBox(height: 12),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 10,
            children: [
              Text(
                formaterPrix(p.prixPaye),
                style: const TextStyle(
                  fontFamily: kPolice,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: AppColor.kPrimary,
                ),
              ),
              if (p.prixBarre != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    formaterPrix(p.prixBarre!),
                    style: const TextStyle(
                      fontFamily: kPolice,
                      fontSize: 14,
                      color: AppColor.kGrayscale40,
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
                ),
            ],
          ),
          // Les autres devises du vendeur, juste sous son prix en francs :
          // c'est là qu'un client de la diaspora les cherche.
          if (p.prixDevises.isNotEmpty) ...[
            const SizedBox(height: 12),
            PrixEnDevises(p.prixDevises),
          ],
          if (p.finPromotion != null && p.prixBarre != null) ...[
            const SizedBox(height: 12),
            CompteARebours(fin: p.finPromotion!, onTermine: _charger),
          ],
          // Options à choisir : une ligne de puces par option.
          for (final option in p.options) ...[
            const SizedBox(height: 16),
            Text.rich(
              key: _cleOption(option.libelle),
              TextSpan(
                text: option.libelle,
                children: [
                  if (_choix[option.libelle] != null)
                    TextSpan(
                      text: '  ${_choix[option.libelle]}',
                      style: const TextStyle(
                        fontFamily: kPolice,
                        fontWeight: FontWeight.w500,
                        color: AppColor.kGrayscale40,
                      ),
                    ),
                ],
              ),
              style: TextStyle(
                fontFamily: kPolice,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: _choixManquant && !_choix.containsKey(option.libelle)
                    ? AppColor.kErreur
                    : AppColor.kGrayscaleDark100,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (var i = 0; i < option.valeurs.length; i++)
                  if (option.teinteDe(i) != null)
                    // Le nom de la couleur choisie est déjà écrit à côté du
                    // libellé, au-dessus : la pastille n'est jamais seule.
                    _pastilleOption(
                      option.valeurs[i],
                      option.teinteDe(i)!,
                      _choix[option.libelle] == option.valeurs[i],
                      () => setState(
                        () => _choix[option.libelle] = option.valeurs[i],
                      ),
                      epuisee: p.valeurEpuisee(option.valeurs[i]),
                    )
                  else
                    _puceOption(
                      option.valeurs[i],
                      _choix[option.libelle] == option.valeurs[i],
                      () => setState(
                        () => _choix[option.libelle] = option.valeurs[i],
                      ),
                      epuisee: p.valeurEpuisee(option.valeurs[i]),
                    ),
              ],
            ),
            // Le bandeau passe ; cette ligne reste tant que le choix n'est
            // pas fait.
            MessageSousChamp(
              _choixManquant && !_choix.containsKey(option.libelle)
                  ? 'Choisissez une valeur pour continuer.'
                  : null,
            ),
          ],
          // Ce qu'il reste de la déclinaison choisie. Dit maintenant, et pas
          // au paiement : c'est encore le moment d'en prendre une autre.
          if (_variante != null) ...[
            const SizedBox(height: 10),
            _MentionStockVariante(variante: _variante!),
          ],
          if (p.disponible && !p.enRupture) ...[
            const SizedBox(height: 18),
            _selecteurQuantite(),
          ],
          if (p.categorie != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
              decoration: BoxDecoration(
                color: AppColor.kPrimaryLight,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                p.categorie!.nom,
                style: const TextStyle(
                  fontFamily: kPolice,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColor.kPrimary,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Une couleur à choisir : la teinte, cerclée quand elle est retenue.
  ///
  /// Le cercle se pose AUTOUR de la pastille, détaché d'elle. Une bordure
  /// posée dessus rognerait la couleur, et sur une teinte sombre le trait
  /// marine du thème se confondrait avec elle.
  Widget _pastilleOption(
    String nom,
    String code,
    bool choisie,
    VoidCallback onTap, {
    bool epuisee = false,
  }) {
    final couleur = couleurDeCode(code);
    if (couleur == null) {
      return _puceOption(nom, choisie, onTap, epuisee: epuisee);
    }
    return Semantics(
      label: epuisee ? '$nom, épuisée' : nom,
      selected: choisie,
      button: true,
      child: InkWell(
        // Une couleur épuisée ne se choisit pas. Elle reste VISIBLE, barrée :
        // la faire disparaître laisserait croire que le vendeur ne l'a jamais
        // proposée, et le client reviendrait la chercher.
        onTap: epuisee ? null : onTap,
        customBorder: const CircleBorder(),
        child: Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: choisie ? AppColor.kPrimary : Colors.transparent,
              width: 2,
            ),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Opacity(
                opacity: epuisee ? 0.35 : 1,
                child: Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: couleur,
                    shape: BoxShape.circle,
                    // Toujours bordée : sans trait, du blanc sur du blanc
                    // disparaît.
                    border: Border.all(color: AppColor.kLine),
                  ),
                ),
              ),
              if (epuisee)
                // La transparence seule ne suffit pas sur une teinte déjà
                // claire : le trait, lui, se voit sur toutes.
                Transform.rotate(
                  angle: -0.785,
                  child: Container(
                    width: 34,
                    height: 1.6,
                    color: AppColor.kGrayscale40,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _puceOption(
    String texte,
    bool choisie,
    VoidCallback onTap, {
    bool epuisee = false,
  }) {
    return InkWell(
      onTap: epuisee ? null : onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        constraints: const BoxConstraints(minWidth: 46),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: epuisee
              ? AppColor.kBackground
              : (choisie ? AppColor.kPrimary : AppColor.kWhite),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: choisie && !epuisee ? AppColor.kPrimary : AppColor.kLine,
            width: 1.3,
          ),
        ),
        child: Text(
          texte,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: kPolice,
            fontSize: 13,
            fontWeight: FontWeight.w600,
            // Barrée plutôt que retirée : « il n'y a plus de XL » et « ce
            // modèle n'existe pas en XL » ne disent pas la même chose.
            decoration: epuisee ? TextDecoration.lineThrough : null,
            decorationColor: AppColor.kGrayscale40,
            color: epuisee
                ? AppColor.kGrayscale30
                : (choisie ? AppColor.kWhite : AppColor.kGrayscaleDark100),
          ),
        ),
      ),
    );
  }

  Widget _selecteurQuantite() {
    Widget bouton(IconData icone, VoidCallback? action) => Material(
      color: action == null ? AppColor.kLine : AppColor.kPrimaryLight,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: action,
        child: SizedBox(
          width: 36,
          height: 36,
          child: Icon(
            icone,
            size: 18,
            color: action == null ? AppColor.kGrayscale30 : AppColor.kPrimary,
          ),
        ),
      ),
    );

    return Row(
      children: [
        const Text(
          'Quantité',
          style: TextStyle(
            fontFamily: kPolice,
            fontSize: 13.5,
            fontWeight: FontWeight.w600,
            color: AppColor.kGrayscaleDark100,
          ),
        ),
        const SizedBox(width: 10),
        bouton(
          Icons.remove_rounded,
          _quantite > 1 ? () => setState(() => _quantite--) : null,
        ),
        SizedBox(
          width: 44,
          child: Text(
            '$_quantite',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: kPolice,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        bouton(
          Icons.add_rounded,
          _quantite < _quantiteMax ? () => setState(() => _quantite++) : null,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text(
              formaterPrix(p.prixPaye * _quantite),
              style: const TextStyle(
                fontFamily: kPolice,
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: AppColor.kPrimary,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _blocCaracteristiques() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(16),
      decoration: decorationCarte(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Caractéristiques', style: titreSection(15.5)),
          const SizedBox(height: 10),
          for (final c in p.caracteristiques)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: Text(c.libelle, style: texteDiscret(13))),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      c.valeur,
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        fontFamily: kPolice,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppColor.kGrayscaleDark100,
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

  Widget _blocDescription() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      padding: const EdgeInsets.all(16),
      decoration: decorationCarte(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Description', style: titreSection(15.5)),
          const SizedBox(height: 10),
          Text(
            p.description,
            style: const TextStyle(
              fontFamily: kPolice,
              fontSize: 13.5,
              color: AppColor.kGrayscale40,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }

  /// La boutique qui vend : logo, nom et badge, ville, et « Visiter ».
  Widget _blocBoutique() {
    final b = p.boutique!;
    void ouvrir() => Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BoutiquePubliquePage(boutiqueId: b.id, apercu: b),
      ),
    );
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      decoration: decorationCarte(),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppDim.rayonCarte),
          onTap: ouvrir,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    width: 52,
                    height: 52,
                    child: (b.logo ?? '').isNotEmpty
                        ? ImageReseau(
                            b.logo!,
                            largeurServeur: 200,
                            fit: BoxFit.cover,
                            repli: const LogoBoutiqueParDefaut(),
                          )
                        : const LogoBoutiqueParDefaut(),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Vendu par',
                        style: TextStyle(
                          fontFamily: kPolice,
                          fontSize: 11.5,
                          color: AppColor.kGrayscale40,
                        ),
                      ),
                      // Le nom entier, sur deux lignes au besoin, le badge
                      // à sa suite.
                      Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: b.nom),
                            if (b.verifiee)
                              const WidgetSpan(
                                alignment: PlaceholderAlignment.middle,
                                child: Padding(
                                  padding: EdgeInsets.only(left: 4),
                                  child: Icon(
                                    Icons.verified_rounded,
                                    size: 16,
                                    color: AppColor.kSecondary,
                                    semanticLabel: 'Boutique vérifiée',
                                  ),
                                ),
                              ),
                          ],
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: kPolice,
                          fontSize: 15,
                          height: 1.25,
                          fontWeight: FontWeight.w800,
                          color: AppColor.kGrayscaleDark100,
                        ),
                      ),
                      if (b.localisation.isNotEmpty)
                        Row(
                          children: [
                            const Icon(
                              Icons.location_on_outlined,
                              size: 13,
                              color: AppColor.kGrayscale40,
                            ),
                            const SizedBox(width: 2),
                            Flexible(
                              child: Text(
                                b.localisation,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: texteDiscret(12),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                  decoration: BoxDecoration(
                    color: AppColor.kPrimaryLight,
                    borderRadius: BorderRadius.circular(AppDim.rayonPastille),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Visiter',
                        style: TextStyle(
                          fontFamily: kPolice,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: AppColor.kPrimary,
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: AppColor.kPrimary,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _blocSimilaires() {
    if (_similairesEnCours) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 30),
        child: Center(
          child: CircularProgressIndicator(
            color: AppColor.kPrimary,
            strokeWidth: 2.5,
          ),
        ),
      );
    }
    if (_similaires.isEmpty) return const SizedBox.shrink();
    const largeur = 158.0;
    final lignes = LignesCarteProduit.pour(_similaires);
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: EnteteSection(
              'Produits similaires',
              sousTitre: p.categorie?.nom,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: hauteurCarteProduit(largeur, lignes: lignes),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _similaires.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (_, i) => SizedBox(
                width: largeur,
                child: ProduitCard(
                  produit: _similaires[i],
                  avecAjout: true,
                  lignes: lignes,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _barreAchat() {
    // Une déclinaison épuisée éteint le bouton comme le ferait une rupture du
    // produit entier : le client voit tout de suite que ce choix-là ne mène
    // nulle part, au lieu d'appuyer et de lire un refus.
    final actif = p.disponible && !p.enRupture && !_declinaisonEpuisee;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColor.kWhite,
        boxShadow: [
          BoxShadow(
            color: AppColor.kPrimary.withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(
            children: [
              Tooltip(
                message: 'Écrire au vendeur sur WhatsApp',
                child: InkWell(
                  onTap: _whatsapp,
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: AppColor.kWhatsapp,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.chat_rounded,
                      color: AppColor.kWhite,
                      size: 22,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 52,
                  child: ElevatedButton.icon(
                    onPressed: actif ? _ajouter : null,
                    icon: const Icon(Icons.add_shopping_cart_rounded, size: 20),
                    label: Text(
                      !p.disponible
                          ? 'Indisponible'
                          : p.enRupture
                          ? 'Rupture de stock'
                          : _declinaisonEpuisee
                          ? 'Épuisé en ${_variante!.libelle}'
                          : 'Ajouter au panier',
                      style: const TextStyle(
                        fontFamily: kPolice,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColor.kPrimary,
                      foregroundColor: AppColor.kWhite,
                      disabledBackgroundColor: AppColor.kLine,
                      disabledForegroundColor: AppColor.kGrayscale30,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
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

/// Pastille blanche autour d'un bouton posé sur la photo.
class _Pastille extends StatelessWidget {
  final Widget child;
  const _Pastille({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: AppColor.kWhite.withValues(alpha: 0.94),
        shape: BoxShape.circle,
        boxShadow: const [
          BoxShadow(
            color: Color(0x22000000),
            blurRadius: 10,
            offset: Offset(0, 3),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: child,
    );
  }
}

/// « Il en reste 2 en M / Écru » — ou qu'il n'en reste plus.
///
/// C'est la phrase qui manquait. Le stock s'affichait pour le produit entier :
/// « 40 en stock » pendant qu'il ne restait rien en XL. Le client l'apprenait
/// au paiement, après avoir choisi sa livraison et saisi son adresse.
///
/// Les petits restes sont dits en clair : trois pièces ou moins pressent, et
/// c'est honnête — au-delà, le nombre exact n'apprend rien d'utile et rendrait
/// la fiche bavarde.
class _MentionStockVariante extends StatelessWidget {
  final VarianteProduit variante;
  const _MentionStockVariante({required this.variante});

  @override
  Widget build(BuildContext context) {
    final epuisee = variante.enRupture;
    final peu = variante.quantite > 0 && variante.quantite <= 3;
    if (!epuisee && !peu) return const SizedBox.shrink();

    final couleur = epuisee ? AppColor.kErreur : AppColor.kSecondaryDark;
    return Row(
      children: [
        Icon(
          epuisee
              ? Icons.remove_shopping_cart_rounded
              : Icons.local_fire_department_rounded,
          size: 16,
          color: couleur,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            epuisee
                ? 'Plus de stock en ${variante.libelle}'
                : 'Il n\'en reste que ${variante.quantite} en ${variante.libelle}',
            style: TextStyle(
              fontFamily: kPolice,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: couleur,
            ),
          ),
        ),
      ],
    );
  }
}

/// « 4,7 ★ · 23 avis » — et l'invitation à en laisser un quand il n'y en a pas.
///
/// Toujours présente, même à zéro : la ligne vide est la seule porte d'entrée
/// vers le formulaire, et un article qui n'affiche rien n'en recevra jamais
/// le premier.
class _NoteProduit extends StatelessWidget {
  final double note;
  final int nombreAvis;
  final VoidCallback onTap;

  const _NoteProduit({
    required this.note,
    required this.nombreAvis,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final sansAvis = nombreAvis == 0;
    return Semantics(
      button: true,
      label: sansAvis
          ? 'Aucun avis. Donner votre avis'
          : '$note sur 5, $nombreAvis avis',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(
            children: [
              if (!sansAvis) ...[
                for (var i = 1; i <= 5; i++)
                  Icon(
                    i <= note.round()
                        ? Icons.star_rounded
                        : Icons.star_border_rounded,
                    size: 17,
                    color: AppColor.kSecondary,
                  ),
                const SizedBox(width: 6),
                Text(
                  noteLisible(note),
                  style: const TextStyle(
                    fontFamily: kPolice,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: AppColor.kGrayscaleDark100,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '($nombreAvis avis)',
                  style: const TextStyle(
                    fontFamily: kPolice,
                    fontSize: 12.5,
                    color: AppColor.kGrayscale40,
                  ),
                ),
              ] else ...[
                const Icon(
                  Icons.star_border_rounded,
                  size: 17,
                  color: AppColor.kGrayscale40,
                ),
                const SizedBox(width: 6),
                const Text(
                  'Aucun avis — soyez le premier',
                  style: TextStyle(
                    fontFamily: kPolice,
                    fontSize: 12.5,
                    color: AppColor.kGrayscale40,
                  ),
                ),
              ],
              const SizedBox(width: 4),
              const Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: AppColor.kGrayscale40,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

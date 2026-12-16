import 'package:saambiz/core/widgets/messages.dart';
import 'dart:async';
import 'package:saambiz/core/widgets/image_produit.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:saambiz/core/theme/police.dart';
import 'package:saambiz/features/categories/presentation/widgets/pastille_couleur.dart';
import 'package:intl/intl.dart';

import '../../../../core/theme/app_color.dart';
import '../../../../core/widgets/animations.dart';
import '../../../../injection_container.dart';
import '../../../commande/data/models/panier_item.dart';
import '../../../commande/data/services/panier_service.dart';
import '../../../commande/presentation/pages/panier_page.dart';
import '../../data/favoris_produits.dart';
import '../../data/produit_catalogue.dart';
import '../pages/produit_detail_page.dart';
import 'compte_a_rebours.dart';
import '../../../../core/utils/texte.dart';

/// Prix en francs avec séparateur de milliers : « 83 297 FCFA ».
final _francs = NumberFormat.decimalPattern('fr_FR');

/// Montant avec espace insécable classique entre les milliers : l'espace
/// fine du format français disparaissait presque à l'écran (« 29900 »).
String formaterMontant(double montant) =>
    _francs.format(montant.round()).replaceAll('\u202F', '\u00A0');

String formaterPrix(double montant) => '${formaterMontant(montant)} FCFA';

/// Hauteur du bloc sous la photo d'une [ProduitCard] : le nom sur deux
/// lignes, le prix, la ligne du prix barré et celle des couleurs, toutes
/// réservées même vides pour que les cartes d'une rangée restent alignées.
///
/// Réserver la ligne des couleurs alors que la plupart des produits n'en ont
/// pas coûte quelques pixels à toutes les cartes. C'est le prix de
/// l'alignement : sans elle, une rangée mêlant un produit coloré et un
/// produit sans couleur aurait ses prix à deux hauteurs différentes.
const double _hauteurTexteCarteProduit = 115;

/// Hauteur d'une [ProduitCard] large de [largeur].
///
/// La photo est carrée ([kRatioImageProduit]) : la hauteur se déduit par
/// addition. Un simple rapport largeur/hauteur se trompait dès que la
/// largeur changeait — trop court sur un petit écran, où le prix passait
/// sous la carte, trop haut sur un grand.
///
/// [surFond] : la carte posée sur un fond coloré a sa propre marge blanche.
double hauteurCarteProduit(double largeur, {bool surFond = false}) =>
    largeur + _hauteurTexteCarteProduit + (surFond ? 10 : 0);

/// Grille de produits adaptée à la largeur de l'écran.
///
/// [marge] : le retrait horizontal de la liste qui reçoit cette grille, sans
/// lequel la largeur d'une colonne — et donc la hauteur d'une carte — serait
/// surestimée.
SliverGridDelegate grilleProduits(BuildContext context, {double marge = 16}) {
  final ecran = MediaQuery.sizeOf(context).width;
  final colonnes = ecran >= 900
      ? 4
      : ecran >= 600
      ? 3
      : 2;
  const espace = 12.0;
  final largeurCarte = (ecran - 2 * marge - espace * (colonnes - 1)) / colonnes;
  return SliverGridDelegateWithFixedCrossAxisCount(
    crossAxisCount: colonnes,
    crossAxisSpacing: espace,
    mainAxisSpacing: 18,
    mainAxisExtent: hauteurCarteProduit(largeurCarte),
  );
}

/// Montant suivi de « FCFA » en plus petit : le chiffre se lit d'abord.
class PrixTexte extends StatelessWidget {
  final double montant;
  final double taille;
  final Color couleur;
  const PrixTexte(
    this.montant, {
    super.key,
    this.taille = 15,
    this.couleur = AppColor.kPrimary,
  });

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: formaterMontant(montant)),
          TextSpan(
            text: ' FCFA',
            style: TextStyle(
              fontSize: taille * 0.68,
              fontWeight: FontWeight.w700,
              letterSpacing: 0,
            ),
          ),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontFamily: kPolice,
        fontSize: taille,
        fontWeight: FontWeight.w800,
        color: couleur,
        fontFeatures: const [FontFeature.tabularFigures()],
      ),
    );
  }
}

/// Pastille « -11% » : marine sur or, les couleurs du logo.
class PastilleReduction extends StatelessWidget {
  final int pourcentage;
  final double taille;
  const PastilleReduction({
    super.key,
    required this.pourcentage,
    this.taille = 11.5,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: taille * 0.6,
        vertical: taille * 0.28,
      ),
      decoration: BoxDecoration(
        color: AppColor.kSecondary,
        borderRadius: BorderRadius.circular(taille * 0.6),
      ),
      child: Text(
        '-$pourcentage%',
        style: TextStyle(
          fontFamily: kPolice,
          fontSize: taille,
          fontWeight: FontWeight.w800,
          color: AppColor.kPrimary,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// Mention « Rupture de stock », identique partout.
class BadgeRupture extends StatelessWidget {
  final bool compact;
  const BadgeRupture({super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 10,
        vertical: compact ? 3 : 4,
      ),
      decoration: BoxDecoration(
        color: AppColor.kGrayscaleDark100.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        'Rupture de stock',
        style: TextStyle(
          fontFamily: kPolice,
          fontSize: compact ? 10 : 11.5,
          fontWeight: FontWeight.w700,
          color: AppColor.kWhite,
        ),
      ),
    );
  }
}

/// Carte produit : la photo porte la carte, sans cadre autour. Dessous, le
/// nom sur deux lignes et le prix ; le prix d'origine barré seulement s'il
/// y a une remise. Sur la photo : la remise (or), le cœur des favoris et,
/// pour une promotion limitée, le temps qui reste.
///
/// [surFond] : posée sur un fond coloré (bandeau des promotions), la carte
/// reçoit un fond blanc qui la détache.
class ProduitCard extends StatelessWidget {
  final ProduitCatalogue produit;
  final bool surFond;

  /// Bouton « + » à droite du prix, pour ajouter au panier sans ouvrir la
  /// fiche.
  final bool avecAjout;
  const ProduitCard({
    super.key,
    required this.produit,
    this.surFond = false,
    this.avecAjout = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = produit;
    final contenu = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _visuel(),
        const SizedBox(height: 8),
        // Deux lignes réservées : les prix d'une rangée restent alignés,
        // nom court ou long.
        SizedBox(
          height: 35,
          child: Text(
            p.nom,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: kPolice,
              fontSize: 13,
              height: 1.32,
              fontWeight: FontWeight.w600,
              color: AppColor.kGrayscaleDark100,
            ),
          ),
        ),
        // La note de l'article. Réservée elle aussi, même sans avis : une
        // rangée mêlant un produit noté et un produit sans avis aurait sinon
        // ses prix à deux hauteurs différentes.
        SizedBox(height: 15, child: _NoteCarte(produit: p)),
        // Les teintes disponibles, d'un coup d'œil. Le nom n'y tient pas —
        // une carte de grille est trop étroite — et c'est la fiche produit
        // qui le donne, au moment de choisir.
        SizedBox(
          height: 16,
          child: RangPastilles(couleurs: p.couleurs, maximum: 4, taille: 12),
        ),
        // Prix à gauche ; l'ajout au panier à droite, hors de la photo :
        // posé dessus, il cacherait le compte à rebours.
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: PrixTexte(p.prixPaye),
                  ),
                  SizedBox(
                    height: 16,
                    child: p.prixBarre == null
                        ? null
                        : Text(
                            formaterPrix(p.prixBarre!),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: kPolice,
                              fontSize: 11.5,
                              color: AppColor.kGrayscale30,
                              decoration: TextDecoration.lineThrough,
                              decorationColor: AppColor.kGrayscale30,
                            ),
                          ),
                  ),
                ],
              ),
            ),
            if (avecAjout) ...[
              const SizedBox(width: 6),
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: BoutonAjoutPanier(produit: p, taille: 30),
              ),
            ],
          ],
        ),
      ],
    );

    return Pressable(
      echelle: 0.97,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => ouvrirFicheProduit(context, p),
        child: surFond
            ? Container(
                padding: const EdgeInsets.fromLTRB(6, 6, 6, 4),
                decoration: BoxDecoration(
                  color: AppColor.kWhite,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: contenu,
              )
            : contenu,
      ),
    );
  }

  Widget _visuel() {
    final p = produit;
    return ImageProduit(
      p.image,
      largeurServeur: 480,
      rayon: BorderRadius.circular(surFond ? 12 : 14),
      superpositions: [
        if (p.remise > 0)
          Positioned(
            top: 8,
            left: 8,
            child: PastilleReduction(pourcentage: p.remise),
          ),
        if (p.remise == 0 && p.nouveau)
          Positioned(
            top: 8,
            left: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: AppColor.kWhite,
                borderRadius: BorderRadius.circular(7),
              ),
              child: const Text(
                'Nouveau',
                style: TextStyle(
                  fontFamily: kPolice,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: AppColor.kPrimary,
                ),
              ),
            ),
          ),
        // Promotion à durée limitée : le temps qu'il reste, sur la photo.
        if (p.finPromotion != null && p.prixBarre != null)
          Positioned(
            left: 8,
            bottom: 8,
            child: CompteARebours(fin: p.finPromotion!, compact: true),
          ),
        if (!p.disponible)
          Container(
            color: Colors.white.withValues(alpha: 0.72),
            alignment: Alignment.center,
            child: const Text(
              'Indisponible',
              style: TextStyle(
                fontFamily: kPolice,
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColor.kGrayscale40,
              ),
            ),
          ),
        if (p.disponible && p.enRupture) ...[
          Container(color: Colors.white.withValues(alpha: 0.4)),
          const Positioned(
            left: 8,
            bottom: 8,
            child: BadgeRupture(compact: true),
          ),
        ],
        Positioned(
          right: 6,
          top: 6,
          child: BoutonFavoriProduit(produit: p, taille: 32),
        ),
      ],
    );
  }
}

/// « + » rond : ajoute le produit au panier d'un geste. Un produit à options
/// (taille, couleur…) ouvre sa fiche pour les choisir ; un produit
/// indisponible ou épuisé n'a pas de bouton.
class BoutonAjoutPanier extends StatelessWidget {
  final ProduitCatalogue produit;
  final double taille;
  const BoutonAjoutPanier({super.key, required this.produit, this.taille = 32});

  @override
  Widget build(BuildContext context) {
    if (!produit.disponible || produit.enRupture) {
      return const SizedBox.shrink();
    }
    if (produit.aDesOptions) return _bouton(context);
    // Déjà au panier : le « + » devient « − n + », la quantité se règle sur
    // place. À 1, « − » retire le produit et le « + » revient.
    final panier = sl<PanierService>();
    return ListenableBuilder(
      listenable: panier,
      builder: (context, _) {
        PanierItem? ligne;
        for (final it in panier.items) {
          if (it.cle == produit.id) ligne = it;
        }
        return AnimatedSwitcher(
          duration: Mouvement.normal,
          switchInCurve: Curves.easeOutBack,
          transitionBuilder: (enfant, anim) =>
              ScaleTransition(scale: anim, child: enfant),
          child: ligne == null
              ? KeyedSubtree(
                  key: const ValueKey('ajout'),
                  child: _bouton(context),
                )
              : _Quantite(
                  key: const ValueKey('quantite'),
                  ligne: ligne,
                  taille: taille,
                  panier: panier,
                ),
        );
      },
    );
  }

  Widget _bouton(BuildContext context) {
    return Material(
      color: AppColor.kPrimary,
      shape: const CircleBorder(),
      elevation: 2,
      shadowColor: Colors.black26,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () {
          if (produit.aDesOptions) {
            ouvrirFicheProduit(context, produit);
          } else {
            ajouterAuPanier(context, produit);
          }
        },
        child: Tooltip(
          message: 'Ajouter au panier',
          child: SizedBox(
            width: taille,
            height: taille,
            child: Icon(
              Icons.add_rounded,
              size: taille * 0.62,
              color: AppColor.kWhite,
            ),
          ),
        ),
      ),
    );
  }
}

/// « − n + » d'un produit déjà au panier, à la hauteur du bouton « + ».
class _Quantite extends StatelessWidget {
  final PanierItem ligne;
  final double taille;
  final PanierService panier;
  const _Quantite({
    super.key,
    required this.ligne,
    required this.taille,
    required this.panier,
  });

  @override
  Widget build(BuildContext context) {
    Widget pas(IconData icone, String aide, int quantite) => InkWell(
      customBorder: const StadiumBorder(),
      onTap: quantite > 99
          ? null
          : () {
              HapticFeedback.selectionClick();
              panier.changerQuantite(ligne.cle, quantite);
            },
      child: Tooltip(
        message: aide,
        child: SizedBox(
          width: taille,
          height: taille,
          child: Icon(icone, size: taille * 0.55, color: AppColor.kPrimary),
        ),
      ),
    );

    return Material(
      color: AppColor.kPrimaryLight,
      shape: const StadiumBorder(
        side: BorderSide(color: AppColor.kPrimaryBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          pas(
            ligne.quantite <= 1
                ? Icons.delete_outline_rounded
                : Icons.remove_rounded,
            ligne.quantite <= 1 ? 'Retirer du panier' : 'Un de moins',
            ligne.quantite - 1,
          ),
          ConstrainedBox(
            constraints: BoxConstraints(minWidth: taille * 0.55),
            child: Text(
              '${ligne.quantite}',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: kPolice,
                fontWeight: FontWeight.w700,
                fontSize: taille * 0.44,
                color: AppColor.kPrimary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          pas(Icons.add_rounded, 'Un de plus', ligne.quantite + 1),
        ],
      ),
    );
  }
}

/// Cœur des cartes produits : ajoute ou retire le produit des favoris.
class BoutonFavoriProduit extends StatelessWidget {
  final ProduitCatalogue produit;
  final double taille;
  const BoutonFavoriProduit({
    super.key,
    required this.produit,
    this.taille = 34,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<Map<String, dynamic>>>(
      valueListenable: FavorisProduits.liste,
      builder: (context, _, __) {
        final aime = FavorisProduits.contient(produit.id);
        return Material(
          color: AppColor.kWhite.withValues(alpha: 0.94),
          shape: const CircleBorder(),
          elevation: 1.5,
          shadowColor: AppColor.kPrimary.withValues(alpha: 0.2),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () async {
              HapticFeedback.lightImpact();
              final ajoute = await FavorisProduits.basculer(produit);
              if (!context.mounted) return;
              afficherSucces(
                context,
                ajoute ? 'Ajouté à vos favoris' : 'Retiré de vos favoris',
              );
            },
            child: SizedBox(
              width: taille,
              height: taille,
              child: AnimatedSwitcher(
                duration: Mouvement.normal,
                switchInCurve: Curves.easeOutBack,
                transitionBuilder: (enfant, anim) =>
                    ScaleTransition(scale: anim, child: enfant),
                child: Icon(
                  aime ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                  key: ValueKey(aime),
                  size: taille * 0.52,
                  color: aime ? const Color(0xFFE5484D) : AppColor.kGrayscale60,
                  semanticLabel: aime
                      ? 'Retirer des favoris'
                      : 'Ajouter aux favoris',
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Ouvre la fiche détaillée d'un produit.
void ouvrirFicheProduit(BuildContext context, ProduitCatalogue p) {
  Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => ProduitDetailPage(produit: p)));
}

/// Ajoute [p] au panier (avec les [options] choisies) et propose d'aller le
/// voir. Le panier ne contient qu'une boutique à la fois : si le client
/// change de boutique, on lui propose de vider l'ancien panier.
Future<bool> ajouterAuPanier(
  BuildContext context,
  ProduitCatalogue p, {
  int quantite = 1,
  Map<String, String> options = const {},
}) async {
  final panier = sl<PanierService>();
  final item = PanierItem(
    produitId: p.id,
    nom: p.nom,
    prix: p.prixPaye,
    image: p.image,
    vendeurId: p.vendeurId,
    vendeurNom: p.boutique?.nom ?? '',
    options: options,
    quantite: quantite,
  );
  try {
    await panier.ajouter(item);
  } on PanierVendeurDifferentException {
    if (!context.mounted) return false;
    final vider = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Une boutique à la fois',
          style: TextStyle(
            fontFamily: kPolice,
            fontWeight: FontWeight.w700,
            fontSize: 17,
          ),
        ),
        content: const Text(
          'Votre panier contient des articles d\'une autre boutique. '
          'Voulez-vous le vider pour ajouter celui-ci ?',
          style: TextStyle(fontFamily: kPolice, fontSize: 14, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColor.kPrimary,
              foregroundColor: AppColor.kWhite,
              elevation: 0,
            ),
            child: const Text('Vider et ajouter'),
          ),
        ],
      ),
    );
    if (vider != true) return false;
    await panier.vider();
    await panier.ajouter(item);
  }
  if (!context.mounted) return true;

  const duree = Duration(seconds: 3);
  final messager = ScaffoldMessenger.of(context)..clearSnackBars();
  final bandeau = messager.showSnackBar(
    SnackBar(
      content: const Text(
        'Ajouté au panier',
        style: TextStyle(
          fontFamily: kPolice,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
      ),
      backgroundColor: AppColor.kPrimary,
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      duration: duree,
      action: SnackBarAction(
        label: 'Voir le panier',
        textColor: AppColor.kSecondary,
        onPressed: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const PanierPage())),
      ),
    ),
  );
  // Fermeture explicite : avec une action, Flutter ne ferme pas toujours le
  // bandeau quand l'accessibilité est active.
  Timer(duree, () {
    try {
      bandeau.close();
    } catch (_) {
      // Déjà fermé par l'utilisateur, ou remplacé par un autre bandeau.
    }
  });
  return true;
}

/// « ★ 4,7 (23) » sur une carte de grille — rien du tout sans avis.
///
/// Pas de « 0/5 » ni de cinq étoiles vides : un article que personne n'a
/// encore noté n'est pas un article mal noté, et l'afficher comme tel ferait
/// du tort à toute nouvelle fiche.
class _NoteCarte extends StatelessWidget {
  final ProduitCatalogue produit;
  const _NoteCarte({required this.produit});

  @override
  Widget build(BuildContext context) {
    if (!produit.aDesAvis) return const SizedBox.shrink();
    return Semantics(
      label: '${produit.note} sur 5, ${produit.nombreAvis} avis',
      child: ExcludeSemantics(
        child: Row(
          children: [
            const Icon(
              Icons.star_rounded,
              size: 13,
              color: AppColor.kSecondary,
            ),
            const SizedBox(width: 2),
            Text(
              noteLisible(produit.note),
              style: const TextStyle(
                fontFamily: kPolice,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AppColor.kGrayscaleDark100,
              ),
            ),
            const SizedBox(width: 3),
            Flexible(
              child: Text(
                '(${produit.nombreAvis})',
                overflow: TextOverflow.clip,
                softWrap: false,
                style: const TextStyle(
                  fontFamily: kPolice,
                  fontSize: 11,
                  color: AppColor.kGrayscale40,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

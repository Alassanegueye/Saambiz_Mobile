import '../../categories/data/couleur_produit.dart';
import 'variante_produit.dart';
import 'package:saambiz/core/constants/devises.dart';

/// Produit tel que le catalogue public le décrit (`/catalogue/...`).
///
/// Une seule forme pour tout l'espace client : accueil, catégories,
/// recherche, fiche, promotions. Le prix payé, le prix barré, la remise et
/// la fin de promotion (compte à rebours) arrivent déjà calculés.
class ProduitCatalogue {
  final String id;
  final String nom;
  final String description;
  final double prix;
  final double? prixPromo;

  /// Prix d'affichage dans d'autres devises, tels que le vendeur les a
  /// saisis. Le client paie [prixPaye], en francs : aucune remise ne
  /// s'applique à ceux-là, et ils ne servent jamais au panier.
  final List<PrixDevise> prixDevises;
  final int remise;
  final DateTime? finPromotion;
  final String image;
  final List<String> images;
  final String? marque;
  final bool disponible;
  final int stock;
  final bool enRupture;

  /// Ce que le client choisit avant d'ajouter au panier (tailles, parfums…).
  final List<OptionProduit> options;

  /// Le stock déclinaison par déclinaison. Vide quand le vendeur n'en déclare
  /// pas : la fiche se comporte alors comme avant, un seul [stock].
  final List<VarianteProduit> variantes;

  /// Ce qu'il reste pour chaque valeur proposée, par nom affiché
  /// (`{ 'M': 4, 'XL': 0 }`). C'est elle qui permet de barrer « XL » sur la
  /// fiche au lieu de laisser le client le découvrir au paiement.
  ///
  /// Une valeur absente n'est pas en rupture : elle n'est pas suivie.
  final Map<String, int> stockParValeur;

  /// Note moyenne des avis sur CE produit, 0 quand personne ne s'est
  /// prononcé. À ne pas confondre avec la note de la boutique : les deux
  /// jugements sont comptés à part.
  final double note;
  final int nombreAvis;

  /// Informations du vendeur (matière, état…).
  final List<Caracteristique> caracteristiques;
  final CategorieResume? categorie;
  final String vendeurId;
  final BoutiqueResume? boutique;
  final int nombreVentes;
  final bool nouveau;

  const ProduitCatalogue({
    required this.id,
    required this.nom,
    this.description = '',
    required this.prix,
    this.prixPromo,
    this.prixDevises = const [],
    this.remise = 0,
    this.finPromotion,
    this.image = '',
    this.images = const [],
    this.marque,
    this.disponible = true,
    this.stock = 0,
    this.enRupture = false,
    this.options = const [],
    this.variantes = const [],
    this.stockParValeur = const {},
    this.note = 0,
    this.nombreAvis = 0,
    this.caracteristiques = const [],
    this.categorie,
    this.vendeurId = '',
    this.boutique,
    this.nombreVentes = 0,
    this.nouveau = false,
  });

  /// Prix réellement payé.
  double get prixPaye =>
      (prixPromo != null && prixPromo! < prix) ? prixPromo! : prix;

  /// Prix d'origine à barrer, s'il y a une remise.
  double? get prixBarre =>
      (prixPromo != null && prixPromo! < prix) ? prix : null;

  /// Visuels : la galerie, à défaut l'image principale.
  List<String> get visuels {
    final liste = [
      if (image.isNotEmpty) image,
      ...images.where((i) => i.isNotEmpty && i != image),
    ];
    return liste;
  }

  bool get aDesOptions => options.any((o) => o.valeurs.isNotEmpty);

  /// Le vendeur suit-il son stock déclinaison par déclinaison ?
  bool get aDesVariantes => variantes.isNotEmpty;

  bool get aDesAvis => nombreAvis > 0;

  /// Ce qu'il reste pour une valeur proposée, ou `null` si elle n'est pas
  /// suivie. Zéro veut dire « épuisée », et c'est elle qu'on barre.
  int? stockDe(String valeur) => stockParValeur[valeur];

  /// Cette valeur est-elle épuisée ? Faux quand elle n'est pas suivie : on ne
  /// barre pas ce que le vendeur peut encore honorer.
  bool valeurEpuisee(String valeur) => stockParValeur[valeur] == 0;

  /// La déclinaison visée par un choix complet, ou `null`.
  VarianteProduit? varianteDe(Map<String, String> choix) =>
      resoudreVariante(variantes, choix);

  /// Les couleurs proposées, pour un aperçu dans une liste.
  ///
  /// Reconnue par la CLÉ de l'option et non par son libellé : le libellé vient
  /// de la catégorie et peut être réécrit par l'administrateur, la clé non.
  /// Une option de couleurs sans aucune teinte — un produit d'avant le
  /// nuancier — ne rend rien : il n'y a pas de pastille à montrer.
  List<CouleurProduit> get couleurs {
    for (final o in options) {
      if (o.cle != 'couleurs') continue;
      return [
        for (var i = 0; i < o.valeurs.length; i++)
          CouleurProduit(code: o.teinteDe(i), nom: o.valeurs[i]),
      ];
    }
    return const [];
  }

  static double _double(dynamic v) =>
      v is num ? v.toDouble() : double.tryParse('${v ?? ''}') ?? 0;

  factory ProduitCatalogue.fromJson(Map<String, dynamic> j) {
    final promo = j['prixPromo'];
    return ProduitCatalogue(
      id: j['id']?.toString() ?? '',
      nom: j['nom']?.toString() ?? '',
      description: j['description']?.toString() ?? '',
      prix: _double(j['prix']),
      prixPromo: promo == null ? null : _double(promo),
      prixDevises: lirePrixDevises(j['prixDevises']),
      remise: (j['remise'] is num) ? (j['remise'] as num).toInt() : 0,
      finPromotion: j['finPromotion'] == null
          ? null
          : DateTime.tryParse(j['finPromotion'].toString())?.toLocal(),
      image: j['image']?.toString() ?? '',
      images: (j['images'] as List? ?? []).map((e) => e.toString()).toList(),
      marque: j['marque']?.toString(),
      disponible: j['disponible'] != false,
      stock: (j['stock'] is num) ? (j['stock'] as num).toInt() : 0,
      enRupture: j['enRupture'] == true,
      options: (j['options'] as List? ?? [])
          .whereType<Map>()
          .map((e) => OptionProduit.fromJson(Map<String, dynamic>.from(e)))
          .where((o) => o.valeurs.isNotEmpty)
          .toList(),
      variantes: VarianteProduit.liste(j['variantes']),
      stockParValeur: lireStockParValeur(j['stockParValeur']),
      note: _double(j['note']),
      nombreAvis: (j['nombreAvis'] is num)
          ? (j['nombreAvis'] as num).toInt()
          : 0,
      caracteristiques: (j['caracteristiques'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Caracteristique.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      categorie: j['categorie'] is Map
          ? CategorieResume.fromJson(
              Map<String, dynamic>.from(j['categorie'] as Map),
            )
          : null,
      vendeurId: j['vendeurId']?.toString() ?? '',
      boutique: j['boutique'] is Map
          ? BoutiqueResume.fromJson(
              Map<String, dynamic>.from(j['boutique'] as Map),
            )
          : null,
      nombreVentes: (j['nombreVentes'] is num)
          ? (j['nombreVentes'] as num).toInt()
          : 0,
      nouveau: j['nouveau'] == true,
    );
  }
}

/// Une option que l'acheteur choisit : une taille, un parfum, une couleur.
///
/// [valeurs] porte toujours des TEXTES, y compris pour les couleurs : c'est
/// le nom qui part dans le panier et que le vendeur lit sur sa commande.
/// [teintes] vient à côté, rang par rang, et ne sert qu'à montrer la couleur.
/// Elle est vide pour toutes les autres options, et peut l'être aussi pour
/// des couleurs héritées de l'ancien champ texte : on affiche alors le nom
/// seul, sans inventer de pastille.
class OptionProduit {
  final String cle;
  final String libelle;
  final List<String> valeurs;
  final List<String?> teintes;
  const OptionProduit({
    required this.cle,
    required this.libelle,
    required this.valeurs,
    this.teintes = const [],
  });

  /// La teinte de la valeur au rang [i], ou `null`.
  ///
  /// Passe par le rang et jamais par une correspondance de noms : deux
  /// couleurs peuvent porter le même nom, et un décalage peindrait la
  /// mauvaise.
  String? teinteDe(int i) => i < teintes.length ? teintes[i] : null;

  factory OptionProduit.fromJson(Map<String, dynamic> j) {
    final valeurs = (j['valeurs'] as List? ?? [])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .toList();
    final brutes = j['teintes'] as List?;
    return OptionProduit(
      cle: j['cle']?.toString() ?? '',
      libelle: j['libelle']?.toString() ?? j['cle']?.toString() ?? '',
      valeurs: valeurs,
      // Un serveur plus ancien n'envoie rien ; une liste de longueur
      // différente serait désalignée, et on préfère alors aucune pastille à
      // une pastille fausse.
      teintes: brutes == null || brutes.length != valeurs.length
          ? const []
          : brutes.map((e) => e?.toString()).toList(),
    );
  }
}

class Caracteristique {
  final String libelle;
  final String valeur;
  const Caracteristique({required this.libelle, required this.valeur});

  factory Caracteristique.fromJson(Map<String, dynamic> j) => Caracteristique(
    libelle: j['libelle']?.toString() ?? '',
    valeur: j['valeur']?.toString() ?? '',
  );
}

class CategorieResume {
  final String id;
  final String nom;
  final String slug;
  final String? icone;
  const CategorieResume({
    required this.id,
    required this.nom,
    required this.slug,
    this.icone,
  });

  factory CategorieResume.fromJson(Map<String, dynamic> j) => CategorieResume(
    id: j['id']?.toString() ?? '',
    nom: j['nom']?.toString() ?? '',
    slug: j['slug']?.toString() ?? j['id']?.toString() ?? '',
    icone: j['icone']?.toString(),
  );
}

class BoutiqueResume {
  final String id;
  final String nom;
  final String? slug;
  final String? logo;
  final String localisation;
  final String telephone;
  final bool verifiee;

  const BoutiqueResume({
    required this.id,
    required this.nom,
    this.slug,
    this.logo,
    this.localisation = '',
    this.telephone = '',
    this.verifiee = false,
  });

  factory BoutiqueResume.fromJson(Map<String, dynamic> j) => BoutiqueResume(
    id: j['id']?.toString() ?? '',
    nom: j['nom']?.toString() ?? '',
    slug: j['slug']?.toString(),
    logo: j['logo']?.toString(),
    localisation: (j['localisation'] ?? j['ville'] ?? '').toString(),
    telephone: (j['telephone'] ?? j['whatsapp'] ?? '').toString(),
    verifiee: j['verifiee'] == true,
  );
}

/// Une page de résultats.
class PageProduits {
  final List<ProduitCatalogue> produits;
  final int total;
  final int pages;
  final CategorieResume? categorie;
  const PageProduits({
    required this.produits,
    this.total = 0,
    this.pages = 1,
    this.categorie,
  });
}

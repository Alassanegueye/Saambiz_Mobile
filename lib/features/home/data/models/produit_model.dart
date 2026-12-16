import 'package:saambiz/core/constants/devises.dart';

import '../../../catalogue/data/variante_produit.dart';

/// Image supplémentaire d'un produit (galerie multi-images vendeur).
class ProduitImage {
  final String id;
  final String url;
  final int ordre;

  ProduitImage({required this.id, required this.url, this.ordre = 0});

  factory ProduitImage.fromJson(Map<String, dynamic> json) => ProduitImage(
    id: json['id']?.toString() ?? '',
    url: (json['url'] ?? json['image'] ?? '').toString(),
    ordre: (json['ordre'] is int)
        ? json['ordre'] as int
        : int.tryParse(json['ordre']?.toString() ?? '') ?? 0,
  );
}

class ProduitModel {
  final String id;
  final String nom;
  final String description;
  final String prix;

  /// Prix remisé (promotion en cours), ou null.
  final String? prixPromo;

  /// Prix d'affichage dans d'autres devises, saisis par le vendeur.
  /// Informatifs : le prix en francs reste seul à décider de l'encaissement.
  final List<PrixDevise> prixDevises;
  final int quantite;
  final String image;
  final String ville; // extrait de vendeur.boutiques[0].localisation
  final String categorie; // extrait de categorie.nom
  final String vendeurNom; // extrait de vendeur.nom + prenom
  final String vendeurNumero; // extrait de vendeur.nom + prenom
  final String vendeurId; // id du vendeur (pour le panier / commande)
  final String boutiqueId; // id de la boutique (favoris / avis / signalements)
  final List<ProduitImage>?
  images; // galerie d'images supplémentaires (vendeur)
  final String categorieId;

  /// Caractéristiques propres à la catégorie : { tailles: [...], etat: 'Neuf' }.
  /// Un tableau = variantes que le client choisit ; sinon, une information.
  final Map<String, dynamic> attributs;

  /// Le stock déclinaison par déclinaison, quand le vendeur en déclare.
  ///
  /// Vide = stock unique, et [quantite] est alors ce que le vendeur a saisi.
  /// Non vide = [quantite] n'est plus saisi mais CALCULÉ par le serveur comme
  /// la somme des déclinaisons : un seul nombre ne peut pas dire à la fois
  /// « 10 pièces » et « plus de XL ».
  final List<VarianteProduit> variantes;

  /// Mis en ligne par le vendeur (interrupteur « En ligne / Hors ligne »).
  final bool disponible;

  /// Décision de la modération : `approuve`, `en_attente` ou `rejete`. Le
  /// catalogue ne montre aux clients que les produits approuvés, quel que
  /// soit l'interrupteur du vendeur.
  final String statut;

  ProduitModel({
    required this.id,
    required this.nom,
    required this.description,
    required this.prix,
    this.prixPromo,
    this.prixDevises = const [],
    required this.quantite,
    required this.image,
    required this.ville,
    required this.categorie,
    required this.vendeurNom,
    required this.vendeurNumero,
    required this.vendeurId,
    this.boutiqueId = '',
    this.images,
    this.categorieId = '',
    this.attributs = const {},
    this.variantes = const [],
    this.disponible = true,
    this.statut = 'approuve',
  });

  factory ProduitModel.fromJson(Map<String, dynamic> json) {
    // Vendeur
    final vendeur = json['vendeur'] as Map<String, dynamic>?;
    final vPrenom = vendeur?['prenom'] ?? '';
    final vNom = vendeur?['nom'] ?? '';
    final vendeurNom = '$vPrenom $vNom'.trim();
    final vendeurNumero = vendeur?['telephone'] ?? '';
    final vendeurId = (json['vendeurId'] ?? vendeur?['id'] ?? '').toString();

    // Localisation + id (première boutique du vendeur)
    String ville = '';
    String boutiqueId = '';
    if (vendeur != null) {
      final boutiques = vendeur['boutiques'];
      if (boutiques is List && boutiques.isNotEmpty) {
        ville = boutiques[0]['localisation'] ?? '';
        boutiqueId = boutiques[0]['id']?.toString() ?? '';
      }
    }
    // Fallback : à défaut d'id de boutique explicite, on retombe sur le
    // vendeur (cohérent avec le reste du modèle qui suppose 1 boutique/vendeur).
    if (boutiqueId.isEmpty) boutiqueId = vendeurId;

    // Catégorie
    final categorieMap = json['categorie'] as Map<String, dynamic>?;
    final categorie = categorieMap?['nom'] ?? '';

    // Images supplémentaires (galerie vendeur)
    List<ProduitImage>? images;
    final rawImages = json['images'];
    if (rawImages is List) {
      images = rawImages
          .whereType<Map>()
          .map((e) => ProduitImage.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    }

    return ProduitModel(
      id: json['id']?.toString() ?? '',
      nom: json['nom'] ?? '',
      description: json['description'] ?? '',
      prix: json['prix']?.toString() ?? '0',
      prixPromo: (json['prix_promo'] ?? json['prixPromo'])?.toString(),
      // `prixDevises` est la forme publique (avec symbole) ; `prix_devises`
      // est la colonne brute, que renvoie la liste du vendeur.
      prixDevises: lirePrixDevises(json['prixDevises'] ?? json['prix_devises']),
      quantite: (json['quantite'] ?? 0) as int,
      disponible: json['disponible'] != false && json['disponible'] != 'false',
      statut: (json['statut'] ?? 'approuve').toString(),
      image: json['image'] ?? '',
      ville: ville,
      categorie: categorie,
      vendeurNom: vendeurNom,
      vendeurNumero: vendeurNumero,
      vendeurId: vendeurId,
      boutiqueId: boutiqueId,
      images: images,
      categorieId: (json['categorieId'] ?? categorieMap?['id'] ?? '')
          .toString(),
      attributs: json['attributs'] is Map
          ? Map<String, dynamic>.from(json['attributs'] as Map)
          : const {},
      variantes: VarianteProduit.liste(json['variantes']),
    );
  }

  /// Copie avec un autre état « en ligne » (bascule immédiate à l'écran).
  ProduitModel avecDisponible(bool valeur) => ProduitModel(
    id: id,
    nom: nom,
    description: description,
    prix: prix,
    prixPromo: prixPromo,
    prixDevises: prixDevises,
    quantite: quantite,
    image: image,
    ville: ville,
    categorie: categorie,
    vendeurNom: vendeurNom,
    vendeurNumero: vendeurNumero,
    vendeurId: vendeurId,
    boutiqueId: boutiqueId,
    images: images,
    categorieId: categorieId,
    attributs: attributs,
    variantes: variantes,
    disponible: valeur,
    statut: statut,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'nom': nom,
    'description': description,
    'prix': prix,
    'quantite': quantite,
    'image': image,
    'ville': ville,
    'categorie': categorie,
    'vendeurNom': vendeurNom,
  };
}

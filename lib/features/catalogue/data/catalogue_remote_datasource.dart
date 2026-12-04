import 'package:dio/dio.dart';

import '../../../core/connection/garde_reponse.dart';
import 'produit_catalogue.dart';

/// Catalogue public (`/catalogue`) : ouvert aux invités. Le jeton, s'il y en
/// a un, est ajouté par l'intercepteur commun et ne change rien aux données.
class CatalogueRemoteDataSource {
  final Dio dio;
  const CatalogueRemoteDataSource(this.dio);

  /// Les produits portés par [brut].
  ///
  /// `(brut as List? ?? [])` rendait une liste VIDE dès que la forme changeait
  /// — un tableau devenu objet, une clé renommée — et l'écran s'affichait
  /// « aucun produit » sans que rien ne signale la rupture de contrat.
  /// [listeJson] lève à la place une erreur réseau que l'écran met en mots.
  static List<ProduitCatalogue> _liste(Response<dynamic> res, dynamic brut) =>
      listeJson(res, brut)
          .whereType<Map>()
          .map((e) => ProduitCatalogue.fromJson(Map<String, dynamic>.from(e)))
          .toList();

  /// [tri] : recents, populaires, prix_asc, prix_desc, promos.
  Future<PageProduits> produits({
    String? categorie,
    String? boutique,
    String? recherche,
    String? tri,
    bool promo = false,
    int page = 1,
    int limit = 20,
  }) async {
    final res = await dio.get(
      '/catalogue/produits',
      queryParameters: {
        if (categorie != null && categorie.isNotEmpty) 'categorie': categorie,
        if (boutique != null && boutique.isNotEmpty) 'boutique': boutique,
        if (recherche != null && recherche.trim().isNotEmpty)
          'q': recherche.trim(),
        if (tri != null) 'tri': tri,
        if (promo) 'promo': '1',
        'page': page,
        'limit': limit,
      },
    );
    final data = objetJson(res);
    final pagination = data['pagination'] is Map
        ? data['pagination'] as Map
        : const {};
    return PageProduits(
      produits: _liste(res, data['produits']),
      total: (pagination['total'] is num)
          ? (pagination['total'] as num).toInt()
          : 0,
      pages: (pagination['pages'] is num)
          ? (pagination['pages'] as num).toInt()
          : 1,
      categorie: data['categorie'] is Map
          ? CategorieResume.fromJson(
              Map<String, dynamic>.from(data['categorie'] as Map),
            )
          : null,
    );
  }

  /// Fiche d'un produit et ses produits similaires.
  Future<({ProduitCatalogue produit, List<ProduitCatalogue> similaires})>
  detail(String id) async {
    final res = await dio.get('/catalogue/produits/$id');
    final data = objetJson(res);
    return (
      produit: ProduitCatalogue.fromJson(
        sousObjetJson(res, data['produit'], 'produit'),
      ),
      similaires: _liste(res, data['similaires']),
    );
  }

  /// Promotions en cours, celles qui se terminent le plus tôt d'abord.
  Future<List<ProduitCatalogue>> promotions({int limit = 30}) async {
    final res = await dio.get(
      '/catalogue/promotions',
      queryParameters: {'limit': limit},
    );
    return _liste(res, objetJson(res)['produits']);
  }

  /// Boutiques en ligne dont le nom, le slogan, la catégorie ou la ville
  /// contient [recherche].
  Future<List<Map<String, dynamic>>> rechercherBoutiques(
    String recherche, {
    int limit = 10,
  }) async {
    if (recherche.trim().isEmpty) return const [];
    final res = await dio.get(
      '/catalogue/boutiques',
      queryParameters: {'q': recherche.trim(), 'limit': limit},
    );
    final liste = listeJson(res, objetJson(res)['boutiques']);
    return liste
        .whereType<Map>()
        .map((b) => Map<String, dynamic>.from(b))
        .toList();
  }

  /// Boutiques en ligne, page par page : toutes (les plus récentes d'abord)
  /// sans [recherche], sinon celles qui y correspondent.
  Future<({List<Map<String, dynamic>> boutiques, int total, int pages})>
  listerBoutiques({String recherche = '', int page = 1, int limit = 20}) async {
    final res = await dio.get(
      '/catalogue/boutiques',
      queryParameters: {
        if (recherche.trim().isNotEmpty) 'q': recherche.trim(),
        'page': page,
        'limit': limit,
      },
    );
    final data = objetJson(res);
    final boutiques = listeJson(res, data['boutiques'])
        .whereType<Map>()
        .map((b) => Map<String, dynamic>.from(b))
        .toList();
    final total = int.tryParse('${data['total']}') ?? boutiques.length;
    final pages = int.tryParse('${data['pages']}') ?? 1;
    return (boutiques: boutiques, total: total, pages: pages);
  }

  /// Fiche publique d'une boutique.
  ///
  /// [visiteur] : l'identifiant anonyme de l'appareil, à passer SEULEMENT
  /// quand le client ouvre la boutique : le serveur compte alors une visite
  /// (une par personne et par jour). La fiche d'une commande relit la
  /// boutique pour l'afficher, sans le passer.
  Future<Map<String, dynamic>> boutique(String id, {String? visiteur}) async {
    final res = await dio.get(
      '/catalogue/boutiques/$id',
      options: visiteur == null
          ? null
          : Options(headers: {'X-Visiteur': visiteur}),
    );
    return sousObjetJson(res, objetJson(res)['boutique'], 'boutique');
  }
}

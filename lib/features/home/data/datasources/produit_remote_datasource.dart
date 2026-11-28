import 'package:dio/dio.dart';
import '../models/produit_model.dart';
import '../models/boutique_model.dart';
import '../../../../core/services/token_service.dart';
import '../../../../injection_container.dart';
import '../../../../core/utils/app_logger.dart';
import '../../../../core/constants/api_endpoints.dart';

abstract class ProduitRemoteDataSource {
  Future<List<ProduitModel>> getProduits();
  Future<List<ProduitModel>> rechercher(String query);
  Future<List<ProduitModel>> filtrerVille(String ville);
  Future<List<BoutiqueModel>> getBoutiques();

  /// La boutique du vendeur connecté, ou `null` s'il n'en a pas encore.
  Future<BoutiqueModel?> getMaBoutique();
  Future<List<ProduitModel>> getProduitsByBoutique(String boutiqueId);
  Future<String> getWhatsappUrl(String produitId);
  Future<Map<String, dynamic>> getAvisBoutique(String boutiqueId);

  /// L'avis que l'acheteur connecté a déjà laissé sur cette boutique.
  Future<Map<String, dynamic>?> monAvis(String boutiqueId);

  /// Retire l'avis de l'acheteur connecté.
  Future<void> supprimerMonAvis(String boutiqueId);
  Future<Map<String, dynamic>> laisserAvis(
    String boutiqueId,
    int note,
    String? commentaire,
  );
}

class ProduitRemoteDataSourceImpl implements ProduitRemoteDataSource {
  final Dio dio;

  ProduitRemoteDataSourceImpl(this.dio);

  // Erreurs de jeton : rien à faire ici. L'intercepteur Dio renouvelle la
  // session tout seul et ne renvoie à l'écran de connexion que si le serveur
  // la refuse vraiment. Renvoyer ici au moindre 401 déconnectait
  // l'utilisateur dès qu'un renouvellement échouait faute de réseau.
  void _handleAuthError(dynamic e) {}

  //  Extract list helper
  List<dynamic> _extractList(dynamic raw) {
    if (raw is List) return raw;

    if (raw is Map<String, dynamic>) {
      for (final key in [
        'produits',
        'boutiques',
        'data',
        'content',
        'items',
        'results',
        'list',
      ]) {
        if (raw[key] is List) {
          return raw[key] as List;
        }
      }

      final listEntry = raw.entries.firstWhere(
        (e) => e.value is List,
        orElse: () => const MapEntry('', []),
      );

      if (listEntry.value is List) return listEntry.value as List;
    }

    throw Exception('Impossible d\'extraire une liste');
  }

  //  Token
  Future<String?> _getToken() async {
    return await sl<TokenService>().getToken();
  }

  Future<Options> _getOptions() async {
    final token = await _getToken();

    if (token == null || token.isEmpty) {
      throw Exception('Token non disponible');
    }

    return Options(
      headers: {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
    );
  }

  //  Produits
  @override
  Future<List<ProduitModel>> getProduits() async {
    try {
      final response = await dio.get(
        ProduitEndpoints.listeProduits,
        options: await _getOptions(),
      );

      final data = _extractList(response.data);

      return data
          .map((e) => ProduitModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      _handleAuthError(e);
      rethrow;
    }
  }

  //  Boutiques
  @override
  Future<List<BoutiqueModel>> getBoutiques() async {
    try {
      final response = await dio.get(
        ProduitEndpoints.listeBoutiques,
        options: await _getOptions(),
      );

      final data = _extractList(response.data);

      return data
          .map((e) => BoutiqueModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      _handleAuthError(e);
      rethrow;
    }
  }

  @override
  Future<BoutiqueModel?> getMaBoutique() async {
    try {
      final response = await dio.get(
        BoutiqueEndpoints.maBoutique,
        options: await _getOptions(),
      );
      return BoutiqueModel.fromJson(
        response.data['boutique'] as Map<String, dynamic>,
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return null;
      _handleAuthError(e);
      rethrow;
    }
  }

  //  Recherche
  @override
  Future<List<ProduitModel>> rechercher(String query) async {
    try {
      final response = await dio.get(
        ProduitEndpoints.rechercherProduitCategorie,
        queryParameters: {'search': query},
        options: await _getOptions(),
      );

      final data = _extractList(response.data);

      return data
          .map((e) => ProduitModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      _handleAuthError(e);
      rethrow;
    }
  }

  //  Filtrer ville
  @override
  Future<List<ProduitModel>> filtrerVille(String ville) async {
    try {
      final response = await dio.get(
        ProduitEndpoints.filtrerProduitVille,
        queryParameters: {'ville': ville},
        options: await _getOptions(),
      );

      final data = _extractList(response.data);

      return data
          .map((e) => ProduitModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      _handleAuthError(e);
      rethrow;
    }
  }

  //  Produits par boutique
  @override
  Future<List<ProduitModel>> getProduitsByBoutique(String boutiqueId) async {
    try {
      final response = await dio.get(
        ProduitEndpoints.listeProduitParBoutique(boutiqueId),
        options: await _getOptions(),
      );

      final data = _extractList(
        response.data is Map
            ? response.data['produits'] ?? response.data
            : response.data,
      );

      return data
          .map((e) => ProduitModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      _handleAuthError(e);
      rethrow;
    }
  }

  //  WhatsApp, contacter vendeur
  @override
  Future<String> getWhatsappUrl(String produitId) async {
    try {
      final response = await dio.get(
        ProduitEndpoints.contacterVendeurParWhatsapp(produitId),
        options: await _getOptions(),
      );

      final data = response.data;

      if (data is Map<String, dynamic>) {
        final url = data['whatsappUrl']; //  Ici on prend le bon champ
        // L'ADRESSE N'EST PAS JOURNALISÉE. Le backend rend une
        // `https://wa.me/<numéro>` : elle CONTIENT le numéro de téléphone du
        // vendeur. La réponse brute entière et l'adresse extraite étaient
        // toutes deux imprimées. L'identifiant du produit suffit à suivre
        // l'appel, et le champ attendu est présent ou absent — c'est tout ce
        // que la mise au point demande ici.
        logDebug(
          'adresse WhatsApp du produit $produitId : '
          '${url is String && url.isNotEmpty ? 'obtenue' : 'absente'}',
        );

        if (url is String && url.isNotEmpty) {
          return url;
        }
      }

      throw Exception('URL WhatsApp introuvable dans la réponse');
    } catch (e) {
      logDebug('Erreur WhatsApp: $e');
      _handleAuthError(e);
      rethrow;
    }
  }

  // ⭐ Avis / notation boutique
  @override
  Future<Map<String, dynamic>> getAvisBoutique(String boutiqueId) async {
    try {
      final response = await dio.get(AvisEndpoints.boutique(boutiqueId));
      final data = response.data;
      return data is Map<String, dynamic>
          ? data
          : {'moyenne': 0, 'total': 0, 'avis': []};
    } catch (e) {
      _handleAuthError(e);
      rethrow;
    }
  }

  @override
  Future<Map<String, dynamic>> laisserAvis(
    String boutiqueId,
    int note,
    String? commentaire,
  ) async {
    try {
      final response = await dio.post(
        AvisEndpoints.avis,
        data: {
          'boutiqueId': boutiqueId,
          'note': note,
          'commentaire': commentaire,
        },
        options: await _getOptions(),
      );
      final data = response.data;
      return data is Map<String, dynamic> ? data : {};
    } catch (e) {
      _handleAuthError(e);
      rethrow;
    }
  }

  // Relecture et retrait de son propre avis : les deux routes existaient côté
  // backend sans être appelées. Un acheteur ne pouvait donc ni revoir ce qu'il
  // avait écrit, ni le retirer.

  @override
  Future<Map<String, dynamic>?> monAvis(String boutiqueId) async {
    try {
      final response = await dio.get(
        AvisEndpoints.monAvis(boutiqueId),
        options: await _getOptions(),
      );
      final data = response.data;
      if (data is! Map) return null;
      final avis = data['avis'];
      if (avis is Map) return Map<String, dynamic>.from(avis);
      // Pas d'avis encore laissé : le backend répond un objet sans `avis`.
      return data.containsKey('note') ? Map<String, dynamic>.from(data) : null;
    } catch (e) {
      _handleAuthError(e);
      rethrow;
    }
  }

  @override
  Future<void> supprimerMonAvis(String boutiqueId) async {
    try {
      await dio.delete(
        AvisEndpoints.boutique(boutiqueId),
        options: await _getOptions(),
      );
    } catch (e) {
      _handleAuthError(e);
      rethrow;
    }
  }
}

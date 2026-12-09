import '../../../../core/widgets/barre_pagination.dart';
import 'package:dio/dio.dart';
import '../../../../core/demo/donnees_demo.dart';
import '../models/commande_model.dart';
import '../models/facture_model.dart';
import '../../../../core/constants/api_endpoints.dart';

/// Une page de commandes rendue par l'API : dix a la fois, plus de quoi
/// savoir s'il en reste.
class PageCommandes {
  final List<CommandeModel> commandes;
  final Pagination pagination;
  const PageCommandes(this.commandes, this.pagination);
}

abstract class CommandeRemoteDataSource {
  Future<CommandeModel> creerCommande(Map<String, dynamic> body);
  Future<PageCommandes> mesCommandes({String? statut, int page});
  Future<CommandeModel> getCommande(String id);
  Future<CommandeModel> annuler(String id, {String? motif});
  // Retourne l'URL de paiement (ou null pour Wave/à compléter)
  Future<String?> payer(
    String id, {
    required String methode,
    String? numeroTelephone,
  });
  // Vendeur
  Future<PageCommandes> commandesVendeur({String? statut, int page});
  Future<CommandeModel> changerStatut(String id, String statut);
  // Le vendeur confirme avoir reçu le paiement (commande réglée à la livraison).
  Future<CommandeModel> confirmerPaiement(String id);
  // La facture (ou le reçu) d'une commande payée. Le serveur rend un lien
  // signé de dix minutes, jamais le fichier lui-même.
  Future<FactureModel> facture(String id);
  // Commande prise hors de l'application, saisie par le vendeur.
  Future<CommandeModel> creerCommandeVendeur(Map<String, dynamic> body);
  // Retour (acheteur), uniquement si la commande est au statut 'livree'
  Future<void> demandeRetour(String id, {required String raison});
  // Annulation d'une commande en préparation : l'acheteur demande…
  Future<CommandeModel> demanderAnnulation(String id, {required String motif});
  // …et le vendeur répond.
  Future<CommandeModel> repondreAnnulation(
    String id, {
    required bool accepte,
    String? motif,
  });
}

class CommandeRemoteDataSourceImpl implements CommandeRemoteDataSource {
  final Dio dio;
  CommandeRemoteDataSourceImpl(this.dio);

  /// Une page de commandes : la liste, et où elle se situe.
  PageCommandes _pageDepuis(dynamic data) => PageCommandes(
    _parseListe(data),
    Pagination.depuis(
      data is Map ? Map<String, dynamic>.from(data) : null,
    ),
  );

  List<CommandeModel> _parseListe(dynamic data) {
    final raw = (data is Map && data['commandes'] is List)
        ? data['commandes'] as List
        : (data is List ? data : <dynamic>[]);
    return raw
        .map((e) => CommandeModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  CommandeModel _parseUne(dynamic data) {
    final map = (data is Map && data['commande'] is Map)
        ? data['commande'] as Map<String, dynamic>
        : data as Map<String, dynamic>;
    return CommandeModel.fromJson(map);
  }

  @override
  Future<CommandeModel> creerCommande(Map<String, dynamic> body) async {
    final res = await dio.post(CommandeEndpoints.commandes, data: body);
    return _parseUne(res.data);
  }

  @override
  Future<PageCommandes> mesCommandes({String? statut, int page = 1}) async {
    final res = await dio.get(
      CommandeEndpoints.commandes,
      queryParameters: {'page': page, if (statut != null) 'statut': statut},
    );
    return _pageDepuis(res.data);
  }

  @override
  Future<CommandeModel> getCommande(String id) async {
    final res = await dio.get(CommandeEndpoints.commande(id));
    return _parseUne(res.data);
  }

  @override
  Future<CommandeModel> annuler(String id, {String? motif}) async {
    final res = await dio.put(
      CommandeEndpoints.annuler(id),
      data: {if (motif != null && motif.isNotEmpty) 'motif': motif},
    );
    return _parseUne(res.data);
  }

  @override
  Future<String?> payer(
    String id, {
    required String methode,
    String? numeroTelephone,
  }) async {
    final res = await dio.post(
      CommandeEndpoints.payer(id),
      data: {
        'methode': methode,
        if (numeroTelephone != null) 'numeroTelephone': numeroTelephone,
      },
    );
    final data = res.data;
    if (data is Map && data['paymentUrl'] != null) {
      return data['paymentUrl'].toString();
    }
    return null;
  }

  @override
  Future<PageCommandes> commandesVendeur({String? statut, int page = 1}) async {
    if (modeDemo) {
      return PageCommandes(
        commandesDemo().map(CommandeModel.fromJson).toList(),
        const Pagination(),
      );
    }
    final res = await dio.get(
      CommandeEndpoints.commandesVendeur,
      queryParameters: {'page': page, if (statut != null) 'statut': statut},
    );
    return _pageDepuis(res.data);
  }

  @override
  Future<CommandeModel> confirmerPaiement(String id) async {
    final res = await dio.patch(CommandeEndpoints.paiement(id));
    return _parseUne(res.data);
  }

  @override
  Future<FactureModel> facture(String id) async {
    final res = await dio.get(CommandeEndpoints.facture(id));
    final data = res.data;
    final map = (data is Map && data['facture'] is Map)
        ? data['facture'] as Map<String, dynamic>
        : data as Map<String, dynamic>;
    return FactureModel.fromJson(map);
  }

  @override
  Future<CommandeModel> creerCommandeVendeur(Map<String, dynamic> body) async {
    final res = await dio.post(CommandeEndpoints.commandesVendeur, data: body);
    return _parseUne(res.data);
  }

  @override
  Future<CommandeModel> demanderAnnulation(
    String id, {
    required String motif,
  }) async {
    final res = await dio.post(
      CommandeEndpoints.demandeAnnulation(id),
      data: {'motif': motif},
    );
    return _parseUne(res.data);
  }

  @override
  Future<CommandeModel> repondreAnnulation(
    String id, {
    required bool accepte,
    String? motif,
  }) async {
    final res = await dio.patch(
      CommandeEndpoints.demandeAnnulation(id),
      data: {'accepte': accepte, if (motif != null) 'motif': motif},
    );
    return _parseUne(res.data);
  }

  @override
  Future<CommandeModel> changerStatut(String id, String statut) async {
    final res = await dio.patch(
      CommandeEndpoints.statut(id),
      data: {'statut': statut},
    );
    return _parseUne(res.data);
  }

  @override
  Future<void> demandeRetour(String id, {required String raison}) async {
    await dio.post(
      CommandeEndpoints.demandeRetour(id),
      data: {'raison': raison},
    );
  }
}

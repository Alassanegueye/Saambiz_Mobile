import '../datasources/commande_remote_datasource.dart';
import '../models/commande_model.dart';
import '../models/facture_model.dart';

/// Repository commande, fine couche au-dessus du datasource.
class CommandeRepository {
  final CommandeRemoteDataSource remote;
  CommandeRepository(this.remote);

  Future<CommandeModel> creerCommande({
    required List<Map<String, dynamic>> items,
    String modeLivraison = 'livraison',
    String modePaiement = 'en_ligne',
    String? adresseLivraison,
    String? numeroTelephone,
    String? note,
  }) {
    return remote.creerCommande({
      'items': items,
      'modeLivraison': modeLivraison,
      'modePaiement': modePaiement,
      if (adresseLivraison != null) 'adresseLivraison': adresseLivraison,
      if (numeroTelephone != null) 'numeroTelephone': numeroTelephone,
      if (note != null) 'note': note,
    });
  }

  Future<PageCommandes> mesCommandes({String? statut, int page = 1}) =>
      remote.mesCommandes(statut: statut, page: page);

  Future<CommandeModel> getCommande(String id) => remote.getCommande(id);

  Future<CommandeModel> annuler(String id, {String? motif}) =>
      remote.annuler(id, motif: motif);

  Future<String?> payer(
    String id, {
    required String methode,
    String? numeroTelephone,
  }) => remote.payer(id, methode: methode, numeroTelephone: numeroTelephone);

  Future<PageCommandes> commandesVendeur({String? statut, int page = 1}) =>
      remote.commandesVendeur(statut: statut, page: page);

  Future<CommandeModel> changerStatut(String id, String statut) =>
      remote.changerStatut(id, statut);

  Future<CommandeModel> confirmerPaiement(String id) =>
      remote.confirmerPaiement(id);

  Future<FactureModel> facture(String id) => remote.facture(id);

  Future<CommandeModel> demanderAnnulation(String id, String motif) =>
      remote.demanderAnnulation(id, motif: motif);

  Future<CommandeModel> repondreAnnulation(
    String id, {
    required bool accepte,
    String? motif,
  }) => remote.repondreAnnulation(id, accepte: accepte, motif: motif);

  Future<void> demandeRetour(String id, {required String raison}) =>
      remote.demandeRetour(id, raison: raison);
}

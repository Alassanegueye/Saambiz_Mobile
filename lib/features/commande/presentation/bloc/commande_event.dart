import 'package:equatable/equatable.dart';

abstract class CommandeEvent extends Equatable {
  @override
  List<Object?> get props => [];
}

/// Acheteur : charger mes commandes
class LoadMesCommandes extends CommandeEvent {
  final String? statut;

  /// Page demandée : le serveur en rend dix à la fois.
  final int page;
  LoadMesCommandes({this.statut, this.page = 1});
  @override
  List<Object?> get props => [statut, page];
}

/// Vendeur : charger les commandes reçues
class LoadCommandesVendeur extends CommandeEvent {
  final String? statut;
  final int page;
  LoadCommandesVendeur({this.statut, this.page = 1});
  @override
  List<Object?> get props => [statut, page];
}

/// Acheteur : créer une commande à partir du panier
class CreerCommande extends CommandeEvent {
  final List<Map<String, dynamic>> items;
  final String modeLivraison;
  final String modePaiement;
  final String? adresseLivraison;
  final String? numeroTelephone;
  final String? note;

  CreerCommande({
    required this.items,
    this.modeLivraison = 'livraison',
    this.modePaiement = 'en_ligne',
    this.adresseLivraison,
    this.numeroTelephone,
    this.note,
  });

  @override
  List<Object?> get props => [
    items,
    modeLivraison,
    modePaiement,
    adresseLivraison,
    numeroTelephone,
    note,
  ];
}

/// Acheteur : payer une commande en ligne
class PayerCommande extends CommandeEvent {
  final String commandeId;
  final String methode; // 'orange_money' | 'wave'
  final String? numeroTelephone;
  PayerCommande(this.commandeId, {required this.methode, this.numeroTelephone});
  @override
  List<Object?> get props => [commandeId, methode, numeroTelephone];
}

/// Acheteur : annuler une commande
class AnnulerCommande extends CommandeEvent {
  /// Motif facultatif : l'imposer pousserait à écrire n'importe quoi.
  final String? motif;
  final String commandeId;
  AnnulerCommande(this.commandeId, {this.motif});
  @override
  List<Object?> get props => [commandeId, motif];
}

/// Vendeur : faire avancer le statut
class ChangerStatutCommande extends CommandeEvent {
  final String commandeId;
  final String statut;
  ChangerStatutCommande(this.commandeId, this.statut);
  @override
  List<Object?> get props => [commandeId, statut];
}

/// Acheteur : demander l'annulation d'une commande déjà en préparation.
class DemanderAnnulationCommande extends CommandeEvent {
  final String commandeId;
  final String motif;
  DemanderAnnulationCommande(this.commandeId, this.motif);
  @override
  List<Object?> get props => [commandeId, motif];
}

/// Vendeur : accepter ou refuser une demande d'annulation.
class RepondreAnnulationCommande extends CommandeEvent {
  final String commandeId;
  final bool accepte;
  final String? motif;
  RepondreAnnulationCommande(
    this.commandeId, {
    required this.accepte,
    this.motif,
  });
  @override
  List<Object?> get props => [commandeId, accepte, motif];
}

/// Vendeur : confirmer qu'une commande réglée à la livraison a été payée
class ConfirmerPaiementCommande extends CommandeEvent {
  final String commandeId;
  ConfirmerPaiementCommande(this.commandeId);
  @override
  List<Object?> get props => [commandeId];
}

/// Acheteur : demander un retour sur une commande livrée
class DemanderRetourCommande extends CommandeEvent {
  final String commandeId;
  final String raison;
  DemanderRetourCommande(this.commandeId, this.raison);
  @override
  List<Object?> get props => [commandeId, raison];
}

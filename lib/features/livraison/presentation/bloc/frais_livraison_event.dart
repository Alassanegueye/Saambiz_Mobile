import 'package:equatable/equatable.dart';

abstract class FraisLivraisonEvent extends Equatable {
  @override
  List<Object?> get props => [];
}

/// Relire le tarif du vendeur connecté.
class ChargerFraisLivraison extends FraisLivraisonEvent {}

/// Premier tarif. L'écran ne propose cet événement que lorsqu'aucun tarif
/// n'existe ; le serveur refuse le second de toute façon.
class CreerFraisLivraison extends FraisLivraisonEvent {
  final int montant;
  CreerFraisLivraison(this.montant);
  @override
  List<Object?> get props => [montant];
}

class ModifierFraisLivraison extends FraisLivraisonEvent {
  final int montant;
  ModifierFraisLivraison(this.montant);
  @override
  List<Object?> get props => [montant];
}

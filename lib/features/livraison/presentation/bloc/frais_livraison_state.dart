import 'package:equatable/equatable.dart';

import '../../data/models/frais_livraison_model.dart';

abstract class FraisLivraisonState extends Equatable {
  @override
  List<Object?> get props => [];
}

class FraisLivraisonInitial extends FraisLivraisonState {}

class FraisLivraisonChargement extends FraisLivraisonState {}

/// Le tarif lu, ou son absence.
///
/// Un seul état pour les deux cas, et `defini` pour trancher : c'est lui qui
/// décide de l'écran — « Ajouter » tant qu'il n'y a rien, le montant et
/// « Modifier » dès qu'il y a quelque chose. Deux états séparés auraient
/// laissé la porte ouverte à un écran qui montre les deux.
class FraisLivraisonCharges extends FraisLivraisonState {
  final EtatFraisLivraison etat;

  /// Phrase de succès écrite par le serveur, après un enregistrement.
  /// Nulle après une simple lecture : il n'y a alors rien à annoncer.
  final String? succes;

  FraisLivraisonCharges(this.etat, {this.succes});

  bool get defini => etat.defini;
  int? get montant => etat.frais?.montant;

  @override
  List<Object?> get props => [etat.frais?.id, montant, etat.message, succes];
}

class FraisLivraisonErreur extends FraisLivraisonState {
  final String message;
  FraisLivraisonErreur(this.message);
  @override
  List<Object?> get props => [message];
}

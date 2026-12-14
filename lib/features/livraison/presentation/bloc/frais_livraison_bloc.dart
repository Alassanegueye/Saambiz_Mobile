import 'package:dartz/dartz.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/errors/failure.dart';
import '../../data/models/frais_livraison_model.dart';
import '../../data/repositories/frais_livraison_repository.dart';
import 'frais_livraison_event.dart';
import 'frais_livraison_state.dart';

/// Les frais de livraison du vendeur connecté.
///
/// Aucune phrase de succès n'est composée ici : celle qui s'affiche après un
/// enregistrement est celle que le serveur a renvoyée. Les textes écrits dans
/// l'application restent ceux qui ne dépendent d'aucun appel — la validation
/// d'un champ avant l'envoi, et l'absence de réseau.
class FraisLivraisonBloc
    extends Bloc<FraisLivraisonEvent, FraisLivraisonState> {
  final FraisLivraisonRepository repository;

  FraisLivraisonBloc(this.repository) : super(FraisLivraisonInitial()) {
    on<ChargerFraisLivraison>(_onCharger);
    on<CreerFraisLivraison>(_onCreer);
    on<ModifierFraisLivraison>(_onModifier);
  }

  Future<void> _onCharger(
    ChargerFraisLivraison event,
    Emitter<FraisLivraisonState> emit,
  ) async {
    emit(FraisLivraisonChargement());
    final resultat = await repository.mesFrais();
    resultat.fold(
      (f) => emit(FraisLivraisonErreur(f.errorMessage)),
      (etat) => emit(FraisLivraisonCharges(etat)),
    );
  }

  Future<void> _onCreer(
    CreerFraisLivraison event,
    Emitter<FraisLivraisonState> emit,
  ) async {
    emit(FraisLivraisonChargement());
    final resultat = await repository.creer(event.montant);
    _annoncer(emit, resultat);
  }

  Future<void> _onModifier(
    ModifierFraisLivraison event,
    Emitter<FraisLivraisonState> emit,
  ) async {
    emit(FraisLivraisonChargement());
    final resultat = await repository.modifier(event.montant);
    _annoncer(emit, resultat);
  }

  /// Issue d'un enregistrement : l'erreur comme le succès viennent du
  /// serveur. Un second tarif refusé affiche donc la phrase qu'il a écrite,
  /// et non un « conflit » générique.
  void _annoncer(
    Emitter<FraisLivraisonState> emit,
    Either<Failure, EtatFraisLivraison> resultat,
  ) {
    resultat.fold(
      (f) => emit(FraisLivraisonErreur(f.errorMessage)),
      (etat) => emit(FraisLivraisonCharges(etat, succes: etat.message)),
    );
  }
}

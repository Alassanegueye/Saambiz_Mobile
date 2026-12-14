import 'package:dartz/dartz.dart';

import '../../../../core/errors/failure.dart';
import '../../../../core/errors/message_erreur.dart';
import '../datasources/frais_livraison_remote_datasource.dart';
import '../models/frais_livraison_model.dart';

/// Repository des frais de livraison : try/catch → `Either<Failure, T>`
/// au-dessus du datasource, comme les promotions.
///
/// `messageErreurReseau` fait passer le message du serveur en premier : le
/// refus d'un second tarif doit s'afficher tel qu'il a été écrit côté
/// serveur, pas traduit en « conflit avec des données existantes ».
class FraisLivraisonRepository {
  final FraisLivraisonRemoteDataSource remote;
  FraisLivraisonRepository(this.remote);

  String _msg(Object e) => messageErreurReseau(e);

  Future<Either<Failure, EtatFraisLivraison>> mesFrais() async {
    try {
      return Right(await remote.mesFrais());
    } catch (e) {
      return Left(ServerFailure(errorMessage: _msg(e)));
    }
  }

  Future<Either<Failure, EtatFraisLivraison>> creer(int montant) async {
    try {
      return Right(await remote.creer(montant));
    } catch (e) {
      return Left(ServerFailure(errorMessage: _msg(e)));
    }
  }

  Future<Either<Failure, EtatFraisLivraison>> modifier(int montant) async {
    try {
      return Right(await remote.modifier(montant));
    } catch (e) {
      return Left(ServerFailure(errorMessage: _msg(e)));
    }
  }
}

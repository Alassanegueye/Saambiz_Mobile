import 'package:dartz/dartz.dart';
import '../../../../core/errors/failure.dart';
import '../entities/session_ouverte.dart';
import '../../data/datasources/connexion_sociale_source.dart';

/// Connexion uniquement.
///
/// L'inscription passe par `SignupRemoteDataSource` : elle se fait en deux
/// temps, l'adresse étant vérifiée par code avant que le compte n'existe.
abstract class AuthRepository {
  /// Rapporte la session ouverte : l'utilisateur ET le bandeau d'arrivée
  /// composé par le serveur.
  Future<Either<Failure, SessionOuverte>> login(
    String identifiant,
    String motDePasse,
  );

  /// Connexion Google / Apple, à partir de l'identité obtenue du fournisseur.
  Future<Either<Failure, SessionOuverte>> connexionSociale(
    IdentiteSociale identite,
  );
}

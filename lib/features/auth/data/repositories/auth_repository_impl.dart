import 'package:dartz/dartz.dart';
import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/errors/failure.dart';
import '../../../../core/errors/message_erreur.dart';
import '../../../../core/services/comptes_memorises.dart';
import '../../../../core/services/portee_compte.dart';
import '../../../commande/data/services/panier_service.dart';
import '../../../../core/services/token_service.dart';
import '../../../../core/utils/app_logger.dart';
import '../../../../injection_container.dart';
import '../../domain/entities/session_ouverte.dart';
import '../../domain/repositories/auth_repository.dart';
import '../datasources/auth_remote_datasource.dart';
import '../datasources/connexion_sociale_source.dart';
import '../models/user_model.dart';

/// Connexion uniquement.
///
/// L'inscription passe par `SignupRemoteDataSource` : elle se fait en deux
/// temps, l'adresse étant vérifiée par code avant que le compte n'existe.
class AuthRepositoryImpl implements AuthRepository {
  final AuthRemoteDataSource remoteDataSource;

  AuthRepositoryImpl({required this.remoteDataSource});

  @override
  Future<Either<Failure, SessionOuverte>> login(
    String identifiant,
    String motDePasse,
  ) => _ouvrir(() => remoteDataSource.login(identifiant, motDePasse));

  @override
  Future<Either<Failure, SessionOuverte>> connexionSociale(
    IdentiteSociale identite,
  ) => _ouvrir(() => remoteDataSource.connexionSociale(identite));

  /// Appelle le serveur, puis enregistre la session obtenue.
  Future<Either<Failure, SessionOuverte>> _ouvrir(
    Future<AuthResponseModel> Function() appel,
  ) async {
    try {
      final authResponse = await appel();

      await sl<TokenService>().setToken(authResponse.token);
      await sl<TokenService>().setRefreshToken(authResponse.refreshToken);

      await sl<FlutterSecureStorage>().write(
        key: 'user_id',
        value: authResponse.user.id.toString(),
      );

      // Les copies locales (panier, favoris) suivent le compte connecté.
      await PorteeCompte.definir(
        sl<SharedPreferences>(),
        authResponse.user.id.toString(),
      );

      // Le panier du compte rejoint celui de l'appareil.
      //
      // C'est le seul moment où les deux se rapprochent : ensuite, c'est le
      // téléphone qui impose le sien (voir PanierService). Au pire, le
      // rapprochement échoue et le panier de l'appareil reste tel quel — on
      // n'empêche personne d'entrer parce qu'un panier n'a pas pu remonter.
      try {
        await sl<PanierService>().rapprocherAvecLeCompte();
      } catch (e) {
        logDebug('Panier non rapproché après la connexion : $e');
      }

      // Proposé ensuite sur l'écran de connexion (choix du compte). Une
      // panne ici ne doit pas empêcher d'entrer.
      try {
        await sl<ComptesMemorises>().enregistrer(
          authResponse.user,
          authResponse.refreshToken,
        );
      } catch (e) {
        logDebug('Compte non mémorisé après la connexion : $e');
      }

      // Le bandeau d'arrivée voyage avec la session : il a été écrit par le
      // serveur, l'écran de connexion se contentera de l'afficher.
      return Right(
        SessionOuverte(user: authResponse.user, accueil: authResponse.accueil),
      );
    } on DioException catch (e) {
      // Le message du backend passe avant le nôtre : « Identifiant ou mot de
      // passe incorrect » est écrit pour l'utilisateur, « erreur 401 » ne lui
      // apprend rien. Sans réponse (hors ligne, délai dépassé), une phrase en
      // français remplace le message anglais de Dio.
      return Left(
        ServerFailure(
          errorMessage: messageErreurReseau(
            e,
            repli: 'Connexion impossible. Réessayez.',
          ),
          statusCode: e.response?.statusCode,
        ),
      );
    } catch (_) {
      return Left(
        ServerFailure(errorMessage: 'Connexion impossible. Réessayez.'),
      );
    }
  }
}

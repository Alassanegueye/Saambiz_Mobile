import 'package:jwt_decode/jwt_decode.dart';
import 'package:saambiz/core/services/comptes_memorises.dart';
import 'package:saambiz/core/services/session_service.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/services/nettoyage_session.dart';
import '../../../../core/services/token_service.dart';
import '../../../../core/services/fcm_service.dart';
import '../../../../core/utils/app_logger.dart';
import '../../../../injection_container.dart';
import '../../data/datasources/connexion_sociale_source.dart';
import '../../data/models/user_model.dart';
import '../../domain/entities/user.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../domain/usecases/login_user.dart';
import '../signup/interets_page.dart' show effacerInteretsLocaux;
import 'auth_event.dart';
import 'auth_state.dart';

class AuthBloc extends Bloc<AuthEvent, AuthState> {
  final LoginUser loginUser;
  final AuthRepository repository;
  final ConnexionSocialeSource connexionSociale;

  AuthBloc({
    required this.loginUser,
    required this.repository,
    required this.connexionSociale,
  }) : super(AuthInitial()) {
    on<LoginRequested>(_onLoginRequested);
    on<ConnexionSocialeDemandee>(_onConnexionSociale);
    on<RepriseCompteDemandee>(_onRepriseCompte);
    on<ChangementDeCompteDemande>(_onChangementDeCompte);
    on<LogoutRequested>(_onLogoutRequested);
    on<ResetAuthState>((event, emit) {
      emit(AuthInitial());
    });
  }

  Future<void> _onLoginRequested(
    LoginRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(AuthLoading());

    final identifiant = event.email ?? event.telephone;

    if (identifiant == null) {
      emit(const AuthFailure(message: "Email ou téléphone requis"));
      return;
    }

    final result = await loginUser(identifiant, event.mot_de_passe);

    result.fold((failure) => emit(AuthFailure(message: failure.errorMessage)), (
      session,
    ) {
      // L'identifiant suit les incidents remontés : sans lui, une erreur
      // dans la console n'est rattachée à personne, et on ne peut pas
      // rappeler le vendeur qui l'a subie.
      suivreUtilisateur(session.user.id);
      // Le bandeau d'arrivée vient du serveur et traverse l'état tel quel.
      emit(AuthSuccess(user: session.user, accueil: session.accueil));
    });
  }

  Future<void> _onConnexionSociale(
    ConnexionSocialeDemandee event,
    Emitter<AuthState> emit,
  ) async {
    emit(AuthSocialEnCours(event.fournisseur));

    final IdentiteSociale identite;
    try {
      identite = await connexionSociale.obtenir(event.fournisseur);
    } on ConnexionSocialeAnnulee {
      emit(AuthInitial()); // fenêtre fermée : pas de message d'erreur
      return;
    } on ConnexionSocialeIndisponible {
      emit(
        const AuthConnexionIndisponible(
          message:
              'La connexion avec Google arrive bientôt. En attendant, '
              'connectez-vous avec votre e-mail et votre mot de passe.',
        ),
      );
      return;
    } catch (_) {
      final nom = event.fournisseur == FournisseurSocial.google
          ? 'Google'
          : 'Apple';
      emit(AuthFailure(message: 'La connexion avec $nom n\'a pas abouti.'));
      return;
    }

    final result = await repository.connexionSociale(identite);
    result.fold((failure) => emit(AuthFailure(message: failure.errorMessage)), (
      session,
    ) {
      suivreUtilisateur(session.user.id);
      emit(AuthSuccess(user: session.user, accueil: session.accueil));
    });
  }

  Future<void> _onRepriseCompte(
    RepriseCompteDemandee event,
    Emitter<AuthState> emit,
  ) async {
    final compte = event.compte;
    if (!compte.sessionOuverte) {
      emit(AuthCompteAReconnecter(compte));
      return;
    }
    emit(AuthRepriseEnCours(compte.id));

    final resultat = await sl<SessionService>().reprendre(compte);
    switch (resultat.etat) {
      case ResultatRenouvellement.renouvele:
        final token = await sl<TokenService>().getToken();
        try {
          final duJeton = UserModel.fromJson(Jwt.parseJwt(token ?? ''));
          // Le jeton porte l'identité ; téléphone et photo viennent du compte
          // mémorisé, que le jeton ne contient pas.
          final user = UserModel(
            id: duJeton.id,
            nom: duJeton.nom,
            prenom: duJeton.prenom,
            email: duJeton.email,
            mot_de_passe: '',
            adresse: duJeton.adresse,
            telephone: compte.telephone,
            role: duJeton.role,
            photoProfil: compte.photoProfil,
          );
          await sl<ComptesMemorises>().enregistrer(
            user,
            await sl<TokenService>().getRefreshToken(),
          );
          suivreUtilisateur(user.id);
          // Même bandeau qu'après une connexion, et du même endroit : le
          // serveur l'a joint à la session reprise.
          emit(AuthSuccess(user: user, accueil: resultat.accueil));
        } catch (_) {
          emit(AuthCompteAReconnecter(compte));
        }
      case ResultatRenouvellement.refuse:
      case ResultatRenouvellement.aucune:
        // La raison vient du serveur — « déconnecté après une semaine sans
        // activité », « session fermée, jeton déjà utilisé ». S'il n'a rien
        // dit (aucune session à reprendre), le formulaire s'ouvre sans
        // commentaire : l'application n'invente pas d'explication.
        emit(AuthCompteAReconnecter(compte, message: resultat.motif));
      case ResultatRenouvellement.injoignable:
        emit(
          const AuthFailure(
            message: 'Connexion impossible. Vérifiez votre accès à internet.',
          ),
        );
      case ResultatRenouvellement.serveurIndisponible:
        emit(
          const AuthFailure(
            message:
                'Le service est momentanément indisponible. Réessayez dans un instant.',
          ),
        );
    }
  }

  /// Ce qui appartient au compte courant quitte le téléphone (jetons,
  /// identité, goûts locaux). Commun à la déconnexion et au changement de
  /// compte.
  Future<void> _oublierCompteCourant() async {
    await sl<TokenService>().clearToken();
    // Les goûts du compte restent au compte (sur le serveur) : l'invité
    // qui prend la suite sur ce téléphone repart d'un accueil neutre.
    await effacerInteretsLocaux();
    // Portée des copies locales et dernière position : le détail est dans
    // `nettoyage_session.dart`, commun aux quatre chemins de sortie.
    await nettoyerTracesDuCompte(
      prefs: sl<SharedPreferences>(),
      stockage: sl<FlutterSecureStorage>(),
    );
  }

  /// Quitte le compte courant.
  ///
  /// [garderSession] : changement de compte — la session reste sur le
  /// téléphone pour revenir d'un toucher. Sinon (déconnexion), la session est
  /// fermée sur le serveur : le compte reste proposé sur l'écran de
  /// connexion, mais son mot de passe est redemandé.
  Future<void> _quitterCompte(User? quitte, {bool garderSession = true}) async {
    final jetons = sl<TokenService>();
    final refresh = await jetons.getRefreshToken();
    if (!garderSession) {
      var compte = quitte;
      if (compte == null) {
        try {
          compte = UserModel.fromJson(
            Jwt.parseJwt(await jetons.getToken() ?? ''),
          );
        } catch (e) {
          logDebug('Jeton illisible à la déconnexion : $e');
        }
      }
      // Le serveur oublie la session : le jeton ne vaut plus rien.
      await sl<SessionService>().revoquer();
      if (compte != null) {
        await sl<ComptesMemorises>().enregistrer(compte, null);
      }
      await _oublierCompteCourant();
      return;
    }
    if (refresh != null && refresh.isNotEmpty) {
      var compte = quitte;
      if (compte == null) {
        // Session ouverte avant l'arrivée du choix de compte : l'identité est
        // relue dans le jeton.
        try {
          compte = UserModel.fromJson(
            Jwt.parseJwt(await jetons.getToken() ?? ''),
          );
        } catch (e) {
          logDebug('Jeton illisible au changement de compte : $e');
        }
      }
      if (compte != null) {
        await sl<ComptesMemorises>().enregistrer(compte, refresh);
      }
    }
    await _oublierCompteCourant();
  }

  Future<void> _onChangementDeCompte(
    ChangementDeCompteDemande event,
    Emitter<AuthState> emit,
  ) async {
    emit(AuthLoading());
    try {
      // Changer de profil ferme la session du compte quitté : pour y revenir,
      // son mot de passe sera demandé.
      await FcmService.desinscrire();
      suivreUtilisateur(null);
      await _quitterCompte(event.compteQuitte, garderSession: false);
      emit(AuthInitial());
    } catch (e, pile) {
      // Le détail part au journal et à Crashlytics, PAS à l'écran : `$e` est
      // le `toString()` de l'exception, et un DioException y écrit l'adresse
      // appelée, le code d'état et parfois un extrait de la réponse.
      logErreur('changement de compte', e, pile);
      emit(
        const AuthFailure(
          message:
              "Le changement de compte n'a pas abouti. Réessayez dans un "
              'instant.',
        ),
      );
    }
  }

  Future<void> _onLogoutRequested(
    LogoutRequested event,
    Emitter<AuthState> emit,
  ) async {
    emit(AuthLoading());
    try {
      // Avant de quitter la session : ce téléphone ne reçoit plus les
      // notifications push du compte qui part.
      await FcmService.desinscrire();
      suivreUtilisateur(null);
      if (event.compteSupprime) {
        final id = await sl<FlutterSecureStorage>().read(key: 'user_id');
        if (id != null) await sl<ComptesMemorises>().oublier(id);
        await _oublierCompteCourant();
      } else {
        // Déconnexion : la session est fermée sur le serveur. Le compte reste
        // proposé sur l'écran de connexion, avec le mot de passe à saisir.
        await _quitterCompte(event.compteQuitte, garderSession: false);
      }
      emit(AuthInitial());
    } catch (e, pile) {
      // Même règle qu'au changement de compte : le détail au journal, une
      // phrase rédigée à l'écran. C'est le geste après lequel l'utilisateur
      // ne sait plus où il en est — « Erreur lors de la déconnexion :
      // DioException […] » ne lui apprenait rien.
      logErreur('déconnexion', e, pile);
      emit(
        const AuthFailure(
          message: "La déconnexion n'a pas abouti. Réessayez dans un instant.",
        ),
      );
    }
  }
}

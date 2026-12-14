import 'package:saambiz/core/services/session_service.dart';
import 'package:saambiz/core/connection/auth_interceptor.dart';
import 'package:saambiz/core/routes/app_router.dart';

import 'package:saambiz/core/services/comptes_memorises.dart';
import 'package:saambiz/core/services/migration_stockage.dart';
import 'package:saambiz/features/auth/data/datasources/auth_remote_datasource.dart';
import 'package:saambiz/features/auth/data/datasources/connexion_sociale_source.dart';
import 'package:saambiz/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:saambiz/features/auth/domain/repositories/auth_repository.dart';
import 'package:saambiz/features/auth/domain/usecases/login_user.dart';
import 'package:saambiz/features/auth/presentation/bloc/auth_bloc.dart';
import 'package:saambiz/features/home/data/datasources/produit_remote_datasource.dart';
import 'package:saambiz/features/home/data/repositories/produit_repository_impl.dart';
import 'package:saambiz/features/home/presentation/bloc/produit_bloc.dart';
import 'package:saambiz/features/commande/data/datasources/commande_remote_datasource.dart';
import 'package:saambiz/features/commande/data/repositories/commande_repository.dart';
import 'package:saambiz/features/commande/data/services/panier_service.dart';
import 'features/commande/data/datasources/panier_remote_datasource.dart';
import 'package:saambiz/features/commande/presentation/bloc/commande_bloc.dart';
import 'package:saambiz/features/vendeur/data/datasources/vendeur_produit_datasource.dart';
import 'package:saambiz/features/vendeur/data/repositories/vendeur_produit_repository_impl.dart';
import 'package:saambiz/features/vendeur/domain/repositories/vendeur_produit_repository.dart';
import 'package:saambiz/features/vendeur/domain/usecases/get_mes_produits.dart';
import 'package:saambiz/features/vendeur/domain/usecases/get_categories_vendeur.dart';
import 'package:saambiz/features/vendeur/domain/usecases/ajouter_produit.dart';
import 'package:saambiz/features/vendeur/domain/usecases/modifier_produit.dart';
import 'package:saambiz/features/vendeur/domain/usecases/supprimer_produit.dart';
import 'package:saambiz/features/vendeur/domain/usecases/toggle_disponibilite_produit.dart';
import 'package:saambiz/features/vendeur/domain/usecases/dupliquer_produit.dart';
import 'package:saambiz/features/vendeur/domain/usecases/ajouter_images_produit.dart';
import 'package:saambiz/features/vendeur/domain/usecases/supprimer_image_produit.dart';
import 'package:saambiz/features/vendeur/domain/usecases/get_vendeur_dashboard.dart';
import 'package:saambiz/features/vendeur/presentation/bloc/vendeur_produit_bloc.dart';
import 'package:saambiz/features/compte/data/datasources/compte_remote_datasource.dart';
import 'package:saambiz/features/compte/data/repositories/compte_repository_impl.dart';
import 'package:saambiz/features/compte/domain/repositories/compte_repository.dart';
import 'package:saambiz/features/compte/domain/usecases/get_me.dart';
import 'package:saambiz/features/compte/domain/usecases/modifier_profil.dart';
import 'package:saambiz/features/compte/domain/usecases/change_password.dart';
import 'package:saambiz/features/compte/domain/usecases/forgot_password.dart';
import 'package:saambiz/features/compte/domain/usecases/reset_password.dart';
import 'package:saambiz/features/compte/domain/usecases/delete_account.dart';
import 'package:saambiz/features/compte/presentation/bloc/compte_bloc.dart';
import 'package:saambiz/features/boutique/data/datasources/boutique_remote_datasource.dart';
import 'package:saambiz/features/boutique/data/repositories/boutique_repository_impl.dart';
import 'package:saambiz/features/boutique/domain/repositories/boutique_repository.dart';
import 'package:saambiz/features/boutique/domain/usecases/get_ma_boutique.dart';
import 'package:saambiz/features/boutique/domain/usecases/creer_boutique.dart';
import 'package:saambiz/features/boutique/domain/usecases/modifier_boutique.dart';
import 'package:saambiz/features/boutique/domain/usecases/pause_boutique.dart';
import 'package:saambiz/features/boutique/domain/usecases/reactiver_boutique.dart';
import 'package:saambiz/features/boutique/presentation/bloc/boutique_bloc.dart';
import 'package:saambiz/features/vitrine/data/datasources/vitrine_remote_datasource.dart';
import 'package:saambiz/features/vitrine/data/repositories/vitrine_repository_impl.dart';
import 'package:saambiz/features/vitrine/domain/repositories/vitrine_repository.dart';
import 'package:saambiz/features/vitrine/domain/usecases/analyser_logo.dart';
import 'package:saambiz/features/vitrine/domain/usecases/generer_vitrine.dart';
import 'package:saambiz/features/vitrine/domain/usecases/get_ma_vitrine.dart';
import 'package:saambiz/features/vitrine/domain/usecases/get_secteurs_vitrine.dart';
import 'package:saambiz/features/vitrine/domain/usecases/modifier_vitrine.dart';
import 'package:saambiz/features/vitrine/presentation/bloc/vitrine_bloc.dart';
import 'package:saambiz/features/abonnement/data/datasources/abonnement_remote_datasource.dart';
import 'package:saambiz/features/abonnement/data/repositories/abonnement_repository_impl.dart';
import 'package:saambiz/features/abonnement/domain/repositories/abonnement_repository.dart';
import 'package:saambiz/features/abonnement/domain/usecases/get_mon_abonnement.dart';
import 'package:saambiz/features/abonnement/domain/usecases/initier_renouvellement.dart';
import 'package:saambiz/features/abonnement/domain/usecases/get_historique_paiements.dart';
import 'package:saambiz/features/abonnement/domain/usecases/payer.dart';
import 'package:saambiz/features/abonnement/domain/usecases/get_paiement.dart';
import 'package:saambiz/features/abonnement/presentation/bloc/abonnement_bloc.dart';
import 'package:saambiz/features/favoris/data/datasources/favoris_remote_datasource.dart';
import 'package:saambiz/features/favoris/data/repositories/favoris_repository_impl.dart';
import 'package:saambiz/features/favoris/domain/repositories/favoris_repository.dart';
import 'package:saambiz/features/favoris/domain/usecases/basculer_cloche.dart';
import 'package:saambiz/features/favoris/domain/usecases/get_boutiques_suivies.dart';
import 'package:saambiz/features/favoris/domain/usecases/get_statut_suivi.dart';
import 'package:saambiz/features/favoris/domain/usecases/ne_plus_suivre_boutique.dart';
import 'package:saambiz/features/favoris/domain/usecases/suivre_boutique.dart';
import 'package:saambiz/features/favoris/presentation/bloc/favoris_bloc.dart';
import 'package:saambiz/features/messagerie/data/datasources/messagerie_remote_datasource.dart';
import 'package:saambiz/features/messagerie/data/repositories/messagerie_repository.dart';
import 'package:saambiz/features/messagerie/presentation/bloc/messagerie_bloc.dart';
import 'package:saambiz/features/notifications/data/datasources/notifications_remote_datasource.dart';
import 'package:saambiz/features/notifications/data/repositories/notifications_repository.dart';
import 'package:saambiz/features/notifications/presentation/bloc/notifications_bloc.dart';
import 'package:saambiz/features/livraison/data/datasources/frais_livraison_remote_datasource.dart';
import 'package:saambiz/features/livraison/data/repositories/frais_livraison_repository.dart';
import 'package:saambiz/features/livraison/presentation/bloc/frais_livraison_bloc.dart';
import 'package:saambiz/features/promotions/data/datasources/promotions_remote_datasource.dart';
import 'package:saambiz/features/promotions/data/repositories/promotions_repository.dart';
import 'package:saambiz/features/promotions/presentation/bloc/promotions_bloc.dart';
import 'package:saambiz/features/signalements/data/datasources/signalements_remote_datasource.dart';
import 'package:saambiz/features/signalements/data/repositories/signalements_repository.dart';
import 'package:saambiz/features/signalements/presentation/bloc/signalements_bloc.dart';
import 'package:get_it/get_it.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:saambiz/core/config/env.dart';
import 'core/services/config_publique_service.dart';
import 'core/services/token_service.dart';
import 'core/services/socket_service.dart';
import 'core/connection/client_api.dart';
import 'core/widgets/messages.dart';
import 'core/connection/intercepteur_session.dart';
import 'features/vitrine/domain/usecases/supprimer_vitrine.dart';
import 'core/utils/app_logger.dart';

// Service Locator
final sl = GetIt.instance;

Future<void> init() async {
  //================================================
  // INITIALISATION DES SERVICES EXTERNES
  //================================================

  // Contrôle de cohérence de la configuration compilée. Mieux vaut un écran
  // d'erreur explicite au lancement qu'une application de production qui
  // parle à l'API de développement.
  // Plus aucun fichier de configuration n'est lu au démarrage. Le `.env` était
  // déclaré en asset dans `pubspec.yaml` : il partait en clair dans l'APK et
  // dans l'IPA, lisible au simple `unzip`. Toute la configuration vient
  // désormais de `--dart-define`, et le repli de développement est une
  // constante compilée dans `Env`.
  //
  // L'arbitrage doit précéder le contrôle : `Env.verifier()` tournait avant, et
  // validait donc une adresse que l'application n'utilisait pas.
  Env.resoudreApiBaseUrl();
  Env.verifier();

  // SharedPreferences
  final sharedPreferences = await SharedPreferences.getInstance();
  sl.registerLazySingleton(() => sharedPreferences);

  // SecureStorage
  //
  // `first_unlock_this_device` et non `first_unlock` : sans
  // `ThisDeviceOnly`, un élément du trousseau part dans une sauvegarde
  // iTunes/iCloud et **se restaure sur un autre iPhone** — donc les jetons
  // de session, et jusqu'à cinq d'un coup avec `comptes_memorises`. Les
  // éléments déjà écrits par les versions précédentes sont repris par
  // `MigrationStockage` : changer l'option ne vaut que pour les écritures
  // suivantes.
  sl.registerLazySingleton(
    () => const FlutterSecureStorage(
      aOptions: AndroidOptions(encryptedSharedPreferences: true),
      iOptions: IOSOptions(
        accessibility: KeychainAccessibility.first_unlock_this_device,
      ),
    ),
  );

  // Reprise des données écrites par une version antérieure, avant que le
  // panier, les favoris ou la session ne soient lus.
  await MigrationStockage(prefs: sharedPreferences, stockage: sl()).executer();

  //================================================
  // CORE SERVICES
  //================================================

  // Services
  sl.registerLazySingleton(() => TokenService(secureStorage: sl()));
  sl.registerLazySingleton(() => ConfigPubliqueService(sl()));
  sl.registerLazySingleton(() => ComptesMemorises(stockage: sl()));
  sl.registerLazySingleton(
    () => SessionService(
      jetons: sl(),
      comptes: sl(),
      prefs: sl(),
      dio: construireClientSession(Env.apiBaseUrlEffective),
    ),
  );
  sl.registerLazySingleton(() => SocketService(tokenService: sl()));

  //================================================
  // EXTERNAL - DIO HTTP CLIENT
  //================================================

  sl.registerLazySingleton(() {
    // Priorité au --dart-define ; le .env n'intervient que s'il apporte une
    // valeur là où la compilation n'en a pas fourni. L'arbitrage vit dans
    // Env.resoudreApiBaseUrl. Env.verifier() a déjà refusé les configurations
    // incohérentes au démarrage.
    //
    // Tout le réglage du transport — délais, redirections refusées, jeton,
    // rejeu, garde JSON — vit dans core/connection/client_api.dart, avec les
    // raisons de chaque choix et les tests qui les tiennent.
    return construireClientApi(
      baseUrl: Env.apiBaseUrlEffective,
      lireJeton: () => sl<TokenService>().getToken(),
      renouvelerSession: () async {
        final resultat = await sl<SessionService>().renouveler();
        switch (resultat) {
          case ResultatRenouvellement.renouvele:
            return IssueRenouvellement.renouvele;
          case ResultatRenouvellement.refuse:
            return IssueRenouvellement.refuse;
          // Pas de réseau, serveur en panne, ou aucune session à renouveler :
          // la session reste valable, on ne renvoie personne à l'écran de
          // connexion pour une antenne perdue dans un ascenseur.
          case ResultatRenouvellement.injoignable:
          case ResultatRenouvellement.serveurIndisponible:
          case ResultatRenouvellement.aucune:
            return IssueRenouvellement.sansEffet;
        }
      },
      surSessionRefusee: () => AuthInterceptor.navigatorKey.currentState
          ?.pushNamedAndRemoveUntil(AppRouter.loginRoute, (_) => false),
      // Compte suspendu ou supprimé (403 portant un `statut`, posé par
      // `checkActiveUser` côté API). Le jeton d'accès est encore valide pour
      // un moment, mais il ne sert plus a rien : autant fermer la session
      // tout de suite plutôt que de laisser l'utilisateur buter sur le même
      // refus a chaque écran pendant une heure.
      surCompteDesactive: (message) async {
        await sl<SessionService>().fermerSessionLocale();
        AuthInterceptor.navigatorKey.currentState?.pushNamedAndRemoveUntil(
          AppRouter.loginRoute,
          (_) => false,
        );
        // Le bandeau se dessine dans l'overlay du navigateur racine, donc il
        // survit au changement d'écran : le message du serveur s'affiche bien
        // sur l'écran de connexion, et c'est le serveur qui le rédige.
        final contexte = AuthInterceptor.navigatorKey.currentContext;
        if (contexte != null && contexte.mounted && message != null) {
          afficherErreur(contexte, message, titre: 'Compte désactivé');
        }
      },
    );
  });

  //================================================
  // FEATURES - AUTHENTICATION
  //================================================

  // Data Sources
  sl.registerLazySingleton<AuthRemoteDataSource>(
    () => AuthRemoteDataSourceImpl(dio: sl()),
  );

  // Repository
  sl.registerLazySingleton<AuthRepository>(
    () => AuthRepositoryImpl(remoteDataSource: sl()),
  );

  // Use Cases
  sl.registerLazySingleton(() => LoginUser(sl()));

  // BLoC
  sl.registerLazySingleton(() => ConnexionSocialeSource());
  sl.registerFactory(
    () => AuthBloc(loginUser: sl(), repository: sl(), connexionSociale: sl()),
  );

  //================================================
  // FEATURES - HOME (PRODUITS / BOUTIQUES)
  //================================================

  // Data Source (réutilise le Dio partagé configuré avec API_BASE_URL + intercepteur token)
  sl.registerLazySingleton<ProduitRemoteDataSource>(
    () => ProduitRemoteDataSourceImpl(sl()),
  );

  // Repository
  sl.registerLazySingleton(() => ProduitRepository(sl()));

  // BLoC
  sl.registerFactory(() => ProduitBloc(sl()));

  //================================================
  // FEATURES - COMMANDE / PANIER (e-commerce)
  //================================================

  // Panier local persistant (réutilise SharedPreferences)
  // Dio partagé, comme les autres sources distantes.
  sl.registerLazySingleton(() => PanierRemoteDataSource(sl()));
  // `distant` est facultatif : sans lui, le panier reste purement local —
  // c'est ce que font les tests, et ce que fait l'application hors ligne.
  sl.registerLazySingleton(
    () => PanierService(prefs: sl(), distant: sl<PanierRemoteDataSource>()),
  );

  // Data Source (Dio partagé)
  sl.registerLazySingleton<CommandeRemoteDataSource>(
    () => CommandeRemoteDataSourceImpl(sl()),
  );

  // Repository
  sl.registerLazySingleton(() => CommandeRepository(sl()));

  // BLoC
  sl.registerFactory(() => CommandeBloc(sl()));

  //================================================
  // FEATURES - VENDEUR (gestion produits)
  //================================================

  sl.registerLazySingleton(() => VendeurProduitDataSource(sl()));

  sl.registerLazySingleton<VendeurProduitRepository>(
    () => VendeurProduitRepositoryImpl(dataSource: sl()),
  );

  sl.registerLazySingleton(() => GetMesProduits(sl()));
  sl.registerLazySingleton(() => GetCategoriesVendeur(sl()));
  sl.registerLazySingleton(() => AjouterProduitUsecase(sl()));
  sl.registerLazySingleton(() => ModifierProduitUsecase(sl()));
  sl.registerLazySingleton(() => SupprimerProduitUsecase(sl()));
  sl.registerLazySingleton(() => ToggleDisponibiliteProduitUsecase(sl()));
  sl.registerLazySingleton(() => DupliquerProduitUsecase(sl()));
  sl.registerLazySingleton(() => AjouterImagesProduitUsecase(sl()));
  sl.registerLazySingleton(() => SupprimerImageProduitUsecase(sl()));
  sl.registerLazySingleton(() => GetVendeurDashboard(sl()));

  sl.registerFactory(
    () => VendeurProduitBloc(
      getMesProduits: sl(),
      supprimerProduit: sl(),
      toggleDisponibilite: sl(),
    ),
  );

  //================================================
  // FEATURES - COMPTE (profil utilisateur connecté)
  //================================================

  sl.registerLazySingleton<CompteRemoteDataSource>(
    () => CompteRemoteDataSourceImpl(sl()),
  );

  sl.registerLazySingleton<CompteRepository>(
    () => CompteRepositoryImpl(remoteDataSource: sl()),
  );

  sl.registerLazySingleton(() => GetMe(sl()));
  sl.registerLazySingleton(() => ModifierProfil(sl()));
  sl.registerLazySingleton(() => ChangePassword(sl()));
  sl.registerLazySingleton(() => ForgotPassword(sl()));
  sl.registerLazySingleton(() => ResetPassword(sl()));
  sl.registerLazySingleton(() => DeleteAccount(sl()));

  sl.registerFactory(
    () => CompteBloc(
      getMe: sl(),
      modifierProfil: sl(),
      changePassword: sl(),
      forgotPassword: sl(),
      resetPassword: sl(),
      deleteAccount: sl(),
    ),
  );

  //================================================
  // FEATURES - BOUTIQUE (vendeur)
  //================================================

  sl.registerLazySingleton<BoutiqueRemoteDataSource>(
    () => BoutiqueRemoteDataSourceImpl(sl()),
  );

  sl.registerLazySingleton<BoutiqueRepository>(
    () => BoutiqueRepositoryImpl(remoteDataSource: sl()),
  );

  sl.registerLazySingleton(() => GetMaBoutique(sl()));
  sl.registerLazySingleton(() => CreerBoutique(sl()));
  sl.registerLazySingleton(() => ModifierBoutique(sl()));
  sl.registerLazySingleton(() => PauseBoutique(sl()));
  sl.registerLazySingleton(() => ReactiverBoutique(sl()));

  sl.registerFactory(
    () => BoutiqueBloc(
      getMaBoutique: sl(),
      creerBoutique: sl(),
      modifierBoutique: sl(),
      pauseBoutique: sl(),
      reactiverBoutique: sl(),
    ),
  );

  //================================================
  // FEATURES - VITRINE : LE SITE WEB DE LA BOUTIQUE (vendeur)
  //================================================
  // Le site public du vendeur, distinct de sa fiche dans l'application :
  // celle-ci est la même pour toutes les boutiques, pour qu'un client s'y
  // retrouve d'un coup d'œil. Le site web, lui, porte ses couleurs.

  sl.registerLazySingleton<VitrineRemoteDataSource>(
    () => VitrineRemoteDataSourceImpl(sl()),
  );

  sl.registerLazySingleton<VitrineRepository>(
    () => VitrineRepositoryImpl(remoteDataSource: sl()),
  );

  sl.registerLazySingleton(() => GetMaVitrine(sl()));
  sl.registerLazySingleton(() => GetSecteursVitrine(sl()));
  sl.registerLazySingleton(() => AnalyserLogo(sl()));
  sl.registerLazySingleton(() => GenererVitrine(sl()));
  sl.registerLazySingleton(() => ModifierVitrine(sl()));
  sl.registerLazySingleton(() => SupprimerVitrine(sl()));

  sl.registerFactory(
    () => VitrineBloc(
      getMaVitrine: sl(),
      getSecteurs: sl(),
      analyserLogo: sl(),
      genererVitrine: sl(),
      modifierVitrine: sl(),
      supprimerVitrine: sl(),
    ),
  );

  //================================================
  // FEATURES - ABONNEMENT + PAIEMENT (vendeur)
  //================================================

  sl.registerLazySingleton<AbonnementRemoteDataSource>(
    () => AbonnementRemoteDataSourceImpl(sl()),
  );

  sl.registerLazySingleton<AbonnementRepository>(
    () => AbonnementRepositoryImpl(remoteDataSource: sl()),
  );

  sl.registerLazySingleton(() => GetMonAbonnement(sl()));
  sl.registerLazySingleton(() => InitierRenouvellement(sl()));
  sl.registerLazySingleton(() => GetHistoriquePaiements(sl()));
  sl.registerLazySingleton(() => Payer(sl()));
  sl.registerLazySingleton(() => GetPaiement(sl()));

  sl.registerFactory(
    () => AbonnementBloc(
      getMonAbonnement: sl(),
      initierRenouvellement: sl(),
      getHistoriquePaiements: sl(),
      payer: sl(),
    ),
  );

  //================================================
  // FEATURES - FAVORIS (acheteur)
  //================================================

  sl.registerLazySingleton<FavorisRemoteDataSource>(
    () => FavorisRemoteDataSourceImpl(sl()),
  );
  // Le contrat est enregistré, pas l'implémentation : le bloc et les cas
  // d'usage ne connaissent que l'interface du domaine.
  sl.registerLazySingleton<FavorisRepository>(
    () => FavorisRepositoryImpl(sl()),
  );

  sl.registerLazySingleton(() => GetBoutiquesSuivies(sl()));
  sl.registerLazySingleton(() => SuivreBoutique(sl()));
  sl.registerLazySingleton(() => NePlusSuivreBoutique(sl()));
  sl.registerLazySingleton(() => BasculerCloche(sl()));
  sl.registerLazySingleton(() => GetStatutSuivi(sl()));

  sl.registerFactory(
    () => FavorisBloc(
      getBoutiquesSuivies: sl(),
      suivreBoutique: sl(),
      nePlusSuivreBoutique: sl(),
      basculerCloche: sl(),
    ),
  );

  //================================================
  // FEATURES - MESSAGERIE (temps réel via socket + REST)
  //================================================

  sl.registerLazySingleton<MessagerieRemoteDataSource>(
    () => MessagerieRemoteDataSourceImpl(sl()),
  );
  sl.registerLazySingleton(() => MessagerieRepository(sl()));
  sl.registerFactory(() => MessagerieBloc(sl()));

  //================================================
  // FEATURES - NOTIFICATIONS (temps réel via socket + REST) + device token
  //================================================

  sl.registerLazySingleton<NotificationsRemoteDataSource>(
    () => NotificationsRemoteDataSourceImpl(sl()),
  );
  sl.registerLazySingleton(() => NotificationsRepository(sl()));
  sl.registerFactory(() => NotificationsBloc(sl()));

  //================================================
  // FEATURES - PROMOTIONS
  //================================================

  sl.registerLazySingleton<PromotionsRemoteDataSource>(
    () => PromotionsRemoteDataSourceImpl(sl()),
  );
  sl.registerLazySingleton(() => PromotionsRepository(sl()));
  sl.registerFactory(() => PromotionsBloc(sl()));

  //================================================
  // FEATURES - FRAIS DE LIVRAISON (VENDEUR)
  //================================================

  sl.registerLazySingleton<FraisLivraisonRemoteDataSource>(
    () => FraisLivraisonRemoteDataSourceImpl(sl()),
  );
  sl.registerLazySingleton(() => FraisLivraisonRepository(sl()));
  sl.registerFactory(() => FraisLivraisonBloc(sl()));

  //================================================
  // FEATURES - SIGNALEMENTS
  //================================================

  sl.registerLazySingleton<SignalementsRemoteDataSource>(
    () => SignalementsRemoteDataSourceImpl(sl()),
  );
  sl.registerLazySingleton(() => SignalementsRepository(sl()));
  sl.registerFactory(() => SignalementsBloc(sl()));

  //================================================
  // DIAGNOSTIC DE LA CONFIGURATION RETENUE
  //================================================

  _annoncerConfiguration();

  // Démarre immédiatement l'écoute des changements d'authentification pour
  // (re)connecter le socket temps réel (messagerie / notifications) sans
  // attendre qu'un écran le résolve explicitement.
  sl<SocketService>();
}

/// Annonce, en débogage, l'adresse que le client HTTP emploie réellement.
///
/// Cette fonction exigeait auparavant `API_BASE_URL`, `AUTH_LOGIN_PATH` et
/// `AUTH_REGISTER_PATH` dans le `.env`, et **levait** si l'une manquait — y
/// compris en release, où la valeur du fichier était de toute façon ignorée.
/// Le `.env` était donc indispensable à une application publiée pour un
/// contrôle qui n'y servait à rien, et c'est ce qui le retenait dans les assets.
///
/// Les deux chemins d'authentification ne sont plus de la configuration :
/// `AUTH_REGISTER_PATH` n'était lu par personne, et `AUTH_LOGIN_PATH` est
/// revenu dans `AuthEndpoints`. Quant à `API_BASE_URL`, `Env.resoudreApiBaseUrl`
/// puis `Env.verifier()` l'arbitrent et le contrôlent déjà, en refusant une
/// adresse vide, en HTTP simple ou de développement en production.
///
/// Ne reste donc que le diagnostic, qui garde son intérêt : la ligne affichait
/// la valeur du `.env` alors que le client HTTP lisait `apiBaseUrlEffective`.
/// Un lancement de production annonçait « http://10.0.2.2:5000 » tout en
/// appelant l'API réelle, et l'on cherchait un problème de configuration qui
/// n'existait pas. La provenance est indiquée, parce que c'est la question
/// suivante.
void _annoncerConfiguration() {
  logDebug(
    ' API Base URL: ${Env.apiBaseUrlEffective}'
    '${Env.apiBaseUrlCompilee ? ' (--dart-define)' : ' (repli de développement)'}',
  );
}

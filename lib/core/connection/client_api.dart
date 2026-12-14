import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

import '../config/env.dart';
import '../constants/infos_app.dart';
import 'garde_reponse.dart';
import 'intercepteur_session.dart';
import 'rejeu_reseau.dart';

// Construction des clients HTTP de l'application.
//
// Rassemblé ici plutôt qu'en ligne dans `injection_container.dart`, où la
// configuration du transport était noyée au milieu de deux cents
// enregistrements de dépendances et où ses intercepteurs étaient
// inatteignables depuis un test.
//
// ## Pourquoi les redirections sont refusées
//
// Dio suit les redirections par défaut, jusqu'à cinq, et accepte la réponse
// de l'hôte d'arrivée comme si elle venait de l'API. Mesuré sur deux serveurs
// locaux : une 302 vers un autre hôte est suivie, et c'est le corps de cet
// autre hôte qui remonte au datasource, `realUri` à l'appui.
//
// Le jeton, lui, ne fuit PAS : `dart:io` ne recopie pas `Authorization` vers
// l'hôte d'arrivée (vérifié par la même sonde). Le risque n'est donc pas le
// vol de session mais la SUBSTITUTION de réponse — un back-end compromis, ou
// simplement mal configuré, fait lire à l'application des données venues
// d'ailleurs.
//
// Le coût de l'interdiction est nul : les routes réelles de l'API ne
// redirigent jamais. Vérifié le 28/11/2026 sur `/prix-abonnement`,
// `/centre-aide`, `/app/config`, `/acheteurs/liste-produits`, `/account/me`
// et `/commandes` — 200 ou 401, aucune 3xx. La seule redirection servie est
// le 301 de Nginx qui pousse HTTP vers HTTPS, et l'application part déjà en
// HTTPS (`Env.verifier()` refuse une base en HTTP simple en production).
//
// Une 3xx devient donc une `DioException` que [messageErreurReseau] met en
// mots, au lieu de données silencieusement venues d'ailleurs.

/// Le client des appels à l'API : jeton, rejeu, garde JSON.
///
/// Les dépendances arrivent par fonctions, pour que ce client se construise
/// dans un test sans le localisateur de services derrière.
Dio construireClientApi({
  required String baseUrl,
  required Future<String?> Function() lireJeton,
  required Future<IssueRenouvellement> Function() renouvelerSession,
  required void Function() surSessionRefusee,
  required Future<void> Function(String? message) surCompteDesactive,
}) {
  final dio = Dio(_optionsCommunes(baseUrl));

  // Ouvrir une connexion HTTPS coûte bien plus cher que la requête elle-même
  // (de 0,4 à 1,2 s, contre 0,1 s). Par défaut, elle est refermée après 15 s
  // d'inactivité : presque chaque geste en rouvrait une. 60 s reste sous le
  // délai de Nginx (75 s), qui fermerait sinon la connexion le premier.
  dio.httpClientAdapter = IOHttpClientAdapter(
    createHttpClient: () =>
        HttpClient()..idleTimeout = const Duration(seconds: 60),
  );

  // Rejeu des lectures quand le réseau a flanché. Posé AVANT celui du jeton :
  // Dio déroule les intercepteurs d'erreur dans l'ordre, et le rejeu doit
  // avoir laissé passer l'erreur pour que le renouvellement de session la voie
  // à son tour sur un 401 — que le rejeu ignore.
  dio.interceptors.add(RejeuReseau(dio));

  dio.interceptors.add(
    IntercepteurSession(
      dio: dio,
      lireJeton: lireJeton,
      renouvelerSession: renouvelerSession,
      surSessionRefusee: surSessionRefusee,
      surCompteDesactive: surCompteDesactive,
    ),
  );

  // En DERNIER : la garde ne doit juger que ce qui a traversé le rejeu et le
  // renouvellement. Dio déroule les intercepteurs de réponse dans l'ordre
  // d'ajout, donc une réponse rejouée avec un jeton neuf est contrôlée, et
  // une page de portail wifi reçue sur la première tentative ne coupe pas le
  // renouvellement de session.
  dio.interceptors.add(GardeReponse());

  return dio;
}

/// Le client réservé au renouvellement de session.
///
/// SANS intercepteur, délibérément : `SessionService` s'en sert pour appeler
/// `/auth/refresh` et `/auth/logout`, et ces appels ne doivent pas pouvoir se
/// déclencher eux-mêmes. Un 401 sur `/auth/refresh` passant par
/// [IntercepteurSession] relancerait un renouvellement, qui relancerait un
/// renouvellement.
Dio construireClientSession(String baseUrl) => Dio(_optionsCommunes(baseUrl));

BaseOptions _optionsCommunes(String baseUrl) => BaseOptions(
  baseUrl: baseUrl,
  connectTimeout: Env.timeoutConnexion,
  receiveTimeout: Env.timeoutReception,
  // Était absent du client de session : un envoi qui se bloquait n'avait
  // aucune borne haute.
  sendTimeout: Env.timeoutEnvoi,
  contentType: 'application/json',
  headers: {
    'Accept': 'application/json',
    // Permet au serveur de reconnaître — et au besoin de refuser — un build
    // ancien, et de distinguer les versions dans ses journaux. `/app/config`
    // sert déjà `minVersionAndroid` et `minVersionIos` ; sans en-tête de
    // version, c'est à l'application seule d'être honnête sur la sienne.
    'X-App-Version': InfosApp.version,
    // Dit au serveur QUI appelle. Il s'en sert à la connexion : un compte
    // d'administration n'a aucun écran ici, et le serveur refuse de lui
    // ouvrir une session depuis l'application plutôt que de livrer des
    // jetons que cet écran refusera ensuite d'utiliser.
    //
    // Ce n'est pas une preuve — un en-tête se falsifie. Les droits restent
    // contrôlés route par route côté serveur ; celui-ci dit seulement par
    // quelle porte on entre.
    'X-Client': 'mobile',
  },
  // Voir la raison en tête de fichier. `maxRedirects: 0` est posé en plus par
  // prudence : selon l'adaptateur, c'est l'un ou l'autre qui est consulté.
  followRedirects: false,
  maxRedirects: 0,
  // Une 3xx n'est plus suivie : il faut donc qu'elle soit traitée comme une
  // erreur, et non rendue au datasource qui la transtyperait en objet JSON.
  validateStatus: (statut) => statut != null && statut >= 200 && statut < 300,
);

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/core/connection/garde_reponse.dart';
import 'package:saambiz/core/errors/message_erreur.dart';
import 'package:saambiz/features/abonnement/data/datasources/abonnement_remote_datasource.dart';
import 'package:saambiz/features/boutique/data/datasources/boutique_remote_datasource.dart';
import 'package:saambiz/features/catalogue/data/catalogue_remote_datasource.dart';
import 'package:saambiz/features/categories/data/categorie.dart';
import 'package:saambiz/features/compte/data/datasources/compte_remote_datasource.dart';
import 'package:saambiz/features/home/data/datasources/accueil_remote_datasource.dart';

/// Une réponse BIEN FORMÉE dont la FORME a changé.
///
/// ## La classe de panne que ces tests ferment
///
/// `GardeReponse` écarte déjà ce qui n'est pas du JSON : la page du portail
/// wifi d'un hôtel, le HTML d'un proxy, un corps vide. Restait la classe
/// voisine, et plus sournoise : du JSON parfaitement valide dont la forme ne
/// correspond plus à ce que l'application attend — un tableau là où elle lit
/// un objet, une clé renommée, une enveloppe ajoutée.
///
/// Les datasources l'écrivaient `res.data as Map<String, dynamic>`. Un
/// `TypeError` en sortait, et Dio ne l'enveloppe PAS dans une `DioException` :
/// il traversait donc la traduction d'erreurs sans être traduit. L'écran se
/// vidait sans un mot, et le journal ne portait qu'un « type cast » sans dire
/// quelle route avait changé.
///
/// Deux choses sont vérifiées ici pour chaque route :
///
///  1. ce qui sort est une `DioException` — donc quelque chose que
///     [messageErreurReseau] sait mettre en mots ;
///  2. la phrase obtenue est en français et ne laisse filtrer ni `TypeError`,
///     ni `DioException`, ni une pile d'appels.
class _Corps implements HttpClientAdapter {
  final Object? corps;
  const _Corps(this.corps);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    jsonEncode(corps),
    200,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );

  @override
  void close({bool force = false}) {}
}

Dio _client(Object? corps) {
  final dio = Dio(BaseOptions(baseUrl: 'https://api.test/saambiz/v1'));
  dio.httpClientAdapter = _Corps(corps);
  return dio;
}

/// Ce que l'utilisateur lirait, pour une route dont la forme a changé.
Future<String> _messagePour(Future<void> Function() appel) async {
  try {
    await appel();
    fail('aucune erreur : la forme inattendue est passée');
  } on DioException catch (e) {
    return messageErreurReseau(e);
  }
}

void main() {
  /// Chaque entrée : une route, et un corps que le serveur pourrait renvoyer
  /// après un changement de contrat. Toutes doivent ressortir en erreur
  /// réseau traduite, et non en `TypeError`.
  final cas = <String, Future<void> Function()>{
    'catalogue : un tableau là où un objet est attendu': () =>
        CatalogueRemoteDataSource(_client([])).produits(),
    'catalogue : la clé « produits » a disparu': () =>
        CatalogueRemoteDataSource(_client({'pagination': {}})).produits(),
    'catalogue : la clé « produit » a disparu de la fiche': () =>
        CatalogueRemoteDataSource(_client({'similaires': []})).detail('1'),
    'catalogue : la clé « similaires » a disparu': () =>
        CatalogueRemoteDataSource(_client({'produit': {}})).detail('1'),
    'catalogue : promotions sans enveloppe connue': () =>
        CatalogueRemoteDataSource(_client({'resultat': []})).promotions(),
    'catalogue : la fiche boutique n\'est plus un objet': () =>
        CatalogueRemoteDataSource(
          _client({'boutique': 'fermée'}),
        ).boutique('1'),
    'catalogue : la liste des boutiques n\'est plus un tableau': () =>
        CatalogueRemoteDataSource(_client({'boutiques': {}})).listerBoutiques(),
    'catalogue : la recherche de boutiques change de forme': () =>
        CatalogueRemoteDataSource(
          _client({'resultats': []}),
        ).rechercherBoutiques('riz'),
    'compte : /account/me rend un tableau': () =>
        CompteRemoteDataSourceImpl(_client([])).getMe(),
    'boutique : ma boutique rend un tableau': () =>
        BoutiqueRemoteDataSourceImpl(_client([])).getMaBoutique(),
    'abonnement : mon abonnement rend un tableau': () =>
        AbonnementRemoteDataSourceImpl(_client([])).monAbonnement(),
    'abonnement : un paiement rend un tableau': () =>
        AbonnementRemoteDataSourceImpl(_client([])).getPaiement('1'),
    'accueil : la page personnalisée rend un tableau': () =>
        AccueilRemoteDataSource(_client([])).charger(),
    'accueil : une section rend un tableau': () =>
        AccueilRemoteDataSource(_client([])).chargerSection('promos'),
    'catégories : la page d\'une catégorie rend un tableau': () =>
        CategoriesRemoteDataSource(_client([])).boutiques('mode'),
  };

  group('Une forme inattendue devient une erreur réseau, pas un plantage', () {
    for (final cle in cas.keys) {
      test(cle, () async {
        final message = await _messagePour(cas[cle]!);

        // Une phrase pour quelqu'un qui vend du riz à Dakar, pas une trace.
        expect(message, isNotEmpty);
        expect(message, isNot(contains('TypeError')));
        expect(message, isNot(contains('DioException')));
        expect(message, isNot(contains('Exception')));
        expect(message, isNot(contains('#0')));
        expect(message, contains(RegExp(r'[a-zà-ÿ]{4}')));
      });
    }

    test('le message est celui de la réponse inattendue', () async {
      final message = await _messagePour(
        () => CatalogueRemoteDataSource(_client([])).produits(),
      );
      expect(
        message,
        'Le serveur a renvoyé une réponse inattendue. Réessayez dans un instant.',
      );
    });

    test(
      'l\'erreur porte la route et la forme reçue, pour le journal',
      () async {
        // Sans ça, « type cast » était tout ce qu'on apprenait d'un incident.
        try {
          await CatalogueRemoteDataSource(_client([])).produits();
          fail('aucune erreur');
        } on DioException catch (e) {
          expect(e.message, contains('/catalogue/produits'));
          expect(e.message, contains('List'));
          expect(e.error, isA<ReponseInattendue>());
        }
      },
    );

    test('la clé fautive est nommée pour un sous-objet', () async {
      try {
        await CatalogueRemoteDataSource(
          _client({'boutique': 'fermée'}),
        ).boutique('1');
        fail('aucune erreur');
      } on DioException catch (e) {
        expect(e.message, contains('boutique'));
        expect(e.message, contains('String'));
      }
    });
  });

  group('Les dégradations voulues sont préservées', () {
    test('les centres d\'intérêt : null, et non une liste vide', () async {
      // `const []` effaçait les centres d'intérêt de la personne : une liste
      // vide se lit « elle n'en a aucun ». `null` veut dire « on garde ce
      // qu'on a », ce que l'appelant sait traiter.
      final interets = await AccueilRemoteDataSource(
        _client({'preferences': []}),
      ).interets();
      expect(interets, isNull);
    });

    test(
      'une liste d\'intérêts réellement vide reste une liste vide',
      () async {
        final interets = await AccueilRemoteDataSource(
          _client({'interets': []}),
        ).interets();
        expect(interets, isEmpty);
      },
    );

    test('les catégories retombent sur la liste de secours', () async {
      // Cette route avait déjà un `catch (_)` : elle ne plantait pas. Le gain
      // est ailleurs — une forme inattendue ne se lit plus « aucune
      // catégorie », elle retombe sur le secours, écrans garnis.
      final liste = await CategoriesRemoteDataSource(
        _client({'liste': []}),
      ).lister(forcer: true);
      expect(liste, isNotEmpty);
    });
  });
}

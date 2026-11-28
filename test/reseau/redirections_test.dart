import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/core/connection/client_api.dart';
import 'package:saambiz/core/connection/intercepteur_session.dart';
import 'package:saambiz/core/errors/message_erreur.dart';

/// Les redirections ne doivent pas être suivies.
///
/// Ces tests montent de VRAIS serveurs HTTP sur la boucle locale, parce que
/// c'est `dart:io` — et non Dio — qui décide de suivre une redirection et de
/// recopier ou non les en-têtes. Un adaptateur simulé ne prouverait rien de ce
/// comportement.
///
/// Ce qui a été mesuré avant le correctif, et qui motive ces tests :
///  * la 302 vers un AUTRE hôte était suivie, et le corps de cet hôte
///    remontait au datasource comme s'il venait de l'API ;
///  * le jeton, lui, ne fuitait pas — `dart:io` ne recopie pas
///    `Authorization` vers l'hôte d'arrivée. Le dernier test le fige, pour
///    qu'une montée de version qui changerait cela se voie ici.
void main() {
  late HttpServer autreHote;
  late HttpServer api;
  late List<String> enTetesVusParAutreHote;
  late int appelsSurAutreHote;

  setUp(() async {
    enTetesVusParAutreHote = [];
    appelsSurAutreHote = 0;

    autreHote = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    autreHote.listen((r) {
      appelsSurAutreHote++;
      r.headers.forEach((nom, valeurs) {
        enTetesVusParAutreHote.add(nom.toLowerCase());
      });
      r.response
        ..statusCode = 200
        ..headers.contentType = ContentType.json
        ..write('{"usurpe":true}');
      r.response.close();
    });

    api = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    api.listen((r) {
      r.response
        ..statusCode = 302
        ..headers.set('location', 'http://127.0.0.1:${autreHote.port}/usurpe');
      r.response.close();
    });
  });

  tearDown(() async {
    await api.close(force: true);
    await autreHote.close(force: true);
  });

  Dio client() => construireClientApi(
    baseUrl: 'http://127.0.0.1:${api.port}',
    lireJeton: () async => 'JETON-DE-TEST',
    renouvelerSession: () async => IssueRenouvellement.sansEffet,
    surSessionRefusee: () {},
    surCompteDesactive: (_) async {},
  );

  test('une 302 vers un autre hôte n\'est pas suivie', () async {
    await expectLater(
      client().get<dynamic>('/commandes'),
      throwsA(isA<DioException>()),
    );
    expect(
      appelsSurAutreHote,
      0,
      reason: "l'autre hôte n'aurait jamais dû être appelé",
    );
  });

  test(
    'le corps de l\'autre hôte ne remonte jamais comme donnée de l\'API',
    () async {
      try {
        final reponse = await client().get<dynamic>('/commandes');
        fail(
          'la requête a abouti et a rendu ${reponse.data} — '
          'la redirection a été suivie',
        );
      } on DioException catch (e) {
        // La réponse conservée est bien la 302 de l'API, pas le 200 de l'autre
        // hôte : rien de ce qu'a écrit l'autre hôte n'a traversé.
        expect(e.response?.statusCode, 302);
        expect(e.response?.data.toString(), isNot(contains('usurpe')));
      }
    },
  );

  test('la 3xx est expliquée à l\'utilisateur en français', () async {
    try {
      await client().get<dynamic>('/commandes');
      fail('la requête aurait dû échouer');
    } on DioException catch (e) {
      final message = messageErreurReseau(e);
      expect(message, contains('autre adresse'));
      // Jamais de message rédigé par Dio, ni de pile d'appel.
      expect(message, isNot(contains('DioException')));
      expect(message, isNot(contains('302')));
    }
  });

  test(
    'le jeton ne part pas vers l\'hôte d\'arrivée (comportement figé)',
    () async {
      // Ce test resterait vert même sans le correctif : `dart:io` ne recopie
      // pas `Authorization` sur une redirection. Il est là pour qu'une montée
      // de version de Dart ou de Dio qui changerait ce comportement se
      // signale ici, et non en production.
      final permissif = Dio(
        BaseOptions(
          baseUrl: 'http://127.0.0.1:${api.port}',
          followRedirects: true,
          maxRedirects: 5,
        ),
      );
      await permissif.get<dynamic>(
        '/commandes',
        options: Options(headers: {'Authorization': 'Bearer JETON-DE-TEST'}),
      );
      expect(appelsSurAutreHote, 1, reason: 'la sonde doit avoir redirigé');
      expect(
        enTetesVusParAutreHote,
        isNot(contains('authorization')),
        reason: 'le jeton a fuité vers l\'hôte d\'arrivée',
      );
    },
  );
}

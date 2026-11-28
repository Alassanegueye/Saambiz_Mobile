import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/features/certification/certification_service.dart';

import '../../helpers/dio_espion.dart';

/// Les copies locales du recto et du verso de la pièce d'identité d'un
/// vendeur restaient dans le cache de l'application indéfiniment : un
/// téléphone revendu, confié à un réparateur, perdu ou volé les livrait.
void main() {
  late Directory bac;
  late DioEspion espion;
  late CertificationService service;
  late File recto;
  late File verso;

  setUp(() async {
    bac = await Directory.systemTemp.createTemp('certification_test');
    recto = File('${bac.path}/recto.jpg')..writeAsBytesSync([1, 2, 3]);
    verso = File('${bac.path}/verso.jpg')..writeAsBytesSync([4, 5, 6]);
    espion = DioEspion();
    service = CertificationService(Dio()..httpClientAdapter = espion);
  });

  tearDown(() {
    if (bac.existsSync()) bac.deleteSync(recursive: true);
  });

  test('envoi réussi : les deux copies quittent l’appareil', () async {
    espion.repond({'message': 'Demande envoyée.'});

    final message = await service.soumettre(
      rectoPath: recto.path,
      versoPath: verso.path,
    );

    expect(message, 'Demande envoyée.');
    // Les photos sont bien parties au serveur…
    expect(espion.champsMultipart['typePiece'], "Pièce d'identité");
    // …et ne sont plus sur le téléphone.
    expect(recto.existsSync(), isFalse);
    expect(verso.existsSync(), isFalse);
  });

  test(
    'envoi refusé : les copies restent, le vendeur doit pouvoir réessayer',
    () async {
      espion.repondErreur(422, corps: {'message': 'Photo illisible.'});

      await expectLater(
        service.soumettre(rectoPath: recto.path, versoPath: verso.path),
        throwsA(isA<DioException>()),
      );

      expect(recto.existsSync(), isTrue);
      expect(verso.existsSync(), isTrue);
    },
  );
}

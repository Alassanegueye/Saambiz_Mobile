import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/core/services/protection_ecran.dart';
import 'package:saambiz/features/certification/certification_page.dart';
import 'package:saambiz/injection_container.dart';

import '../../helpers/dio_espion.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// Ce que le Dart a demandé au natif, dans l'ordre.
  late List<String> appels;

  void brancherCanal({bool implemente = true}) {
    appels = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ProtectionEcran.canal, (appel) async {
          appels.add(appel.method);
          // Le natif répond `notImplemented` à un nom inconnu : volontaire,
          // pour qu'un appel mal orthographié ne passe pas pour un succès.
          if (!implemente) return null;
          return true;
        });
  }

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ProtectionEcran.canal, null);
    return sl.reset();
  });

  group("L'enveloppe de protection d'écran", () {
    setUp(() => brancherCanal());

    test('activer et desactiver atteignent le natif, sous ces noms', () async {
      await ProtectionEcran.activer();
      await ProtectionEcran.desactiver();
      expect(appels, ['activer', 'desactiver']);
    });

    test(
      "une plateforme sans implémentation ne fait pas tomber l'appelant",
      () async {
        // Pas de gestionnaire branché du tout : le canal remonte une
        // MissingPluginException, comme sur le web ou le bureau.
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(ProtectionEcran.canal, null);

        // La protection est un supplément : l'écran doit s'afficher sans elle.
        await expectLater(ProtectionEcran.activer(), completes);
        await expectLater(ProtectionEcran.desactiver(), completes);
      },
    );

    test('une erreur du natif ne fait pas tomber l’appelant', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ProtectionEcran.canal, (_) async {
            throw PlatformException(code: 'ECHEC');
          });
      await expectLater(ProtectionEcran.activer(), completes);
    });
  });

  group("L'écran de certification", () {
    late DioEspion espion;

    setUp(() {
      brancherCanal();
      espion = DioEspion();
      espion.repond({
        'verification': {'statutValidation': 'non_soumis'},
      });
      sl.registerSingleton<Dio>(Dio()..httpClientAdapter = espion);
    });

    testWidgets(
      "protège l'écran à l'ouverture et le rend à la fermeture",
      (tester) async {
        await tester.pumpWidget(
          const MaterialApp(home: CertificationPage()),
        );
        await tester.pumpAndSettle();

        // La pièce d'identité est à l'écran : le système ne doit pas en
        // garder d'image.
        expect(appels, ['activer']);

        // L'écran quitté : le reste de l'application retrouve les captures
        // d'écran, qu'un vendeur a de bonnes raisons d'utiliser.
        await tester.pumpWidget(const MaterialApp(home: SizedBox()));
        await tester.pumpAndSettle();

        expect(appels, ['activer', 'desactiver']);
      },
    );
  });
}

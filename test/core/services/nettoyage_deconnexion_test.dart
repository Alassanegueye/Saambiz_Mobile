import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/core/services/localisation_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      kLatitudeKey: 14.6928,
      kLongitudeKey: -17.4467,
      kLocalisationDemandeeKey: true,
    });
    prefs = await SharedPreferences.getInstance();
  });

  test(
    'quitter le compte efface la position : c’est le domicile de la personne',
    () async {
      await LocalisationService.oublierPosition(prefs);

      expect(prefs.getDouble(kLatitudeKey), isNull);
      expect(prefs.getDouble(kLongitudeKey), isNull);
    },
  );

  test(
    'l’autorisation déjà accordée reste acquise : on ne la redemande pas au '
    'suivant comme si c’était la première fois',
    () async {
      await LocalisationService.oublierPosition(prefs);

      expect(prefs.getBool(kLocalisationDemandeeKey), isTrue);
    },
  );

  test('appelée deux fois, elle ne se plaint pas', () async {
    await LocalisationService.oublierPosition(prefs);
    await LocalisationService.oublierPosition(prefs);
    expect(prefs.getDouble(kLatitudeKey), isNull);
  });
}

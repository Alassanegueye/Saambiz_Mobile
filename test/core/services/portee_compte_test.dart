import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/core/services/portee_compte.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    PorteeCompte.changements.value = 0;
  });

  test('sans compte connecté, la portée est « invité »', () {
    expect(PorteeCompte.lire(prefs), PorteeCompte.invite);
    expect(PorteeCompte.cleDe(prefs, 'panier_items'), 'panier_items.invite');
  });

  test('la clé porte le compte courant', () async {
    await PorteeCompte.definir(prefs, '42');
    expect(PorteeCompte.cleDe(prefs, 'panier_items'), 'panier_items.42');
  });

  test('un identifiant vide vaut « invité »', () async {
    await PorteeCompte.definir(prefs, '42');
    await PorteeCompte.definir(prefs, '');
    expect(PorteeCompte.lire(prefs), PorteeCompte.invite);
  });

  test('un changement de compte est annoncé une fois', () async {
    await PorteeCompte.definir(prefs, '42');
    expect(PorteeCompte.changements.value, 1);

    // Le même compte deux fois de suite (reprise de session, relogin) ne
    // doit pas faire relire le panier pour rien.
    await PorteeCompte.definir(prefs, '42');
    expect(PorteeCompte.changements.value, 1);

    await PorteeCompte.definir(prefs, null);
    expect(PorteeCompte.changements.value, 2);
  });
}

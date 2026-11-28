import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/core/services/localisation_service.dart';
import 'package:saambiz/core/services/nettoyage_session.dart';
import 'package:saambiz/core/services/portee_compte.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Un compte sort du téléphone par quatre chemins (déconnexion volontaire,
/// changement de compte, suppression du compte, session fermée sans lui).
/// Ils passent tous par `nettoyerTracesDuCompte` : c'est elle qu'on vérifie,
/// une fois, plutôt que quatre chemins qui finiraient par diverger.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;
  late FlutterSecureStorage stockage;

  setUp(() async {
    FlutterSecureStorage.setMockInitialValues({
      'user_id': '42',
      'comptes_memorises': '[{"id":"42"}]',
    });
    SharedPreferences.setMockInitialValues({
      PorteeCompte.cle: '42',
      'panier_items.42': '[{"produitId":"p1"}]',
      'saambiz.favoris.produits.42': '[{"id":"p9"}]',
      kLatitudeKey: 14.6928,
      kLongitudeKey: -17.4467,
      kLocalisationDemandeeKey: true,
    });
    prefs = await SharedPreferences.getInstance();
    stockage = const FlutterSecureStorage();
    PorteeCompte.changements.value = 0;
  });

  test('l’identifiant du compte quitte l’appareil', () async {
    await nettoyerTracesDuCompte(prefs: prefs, stockage: stockage);
    expect(await stockage.read(key: 'user_id'), isNull);
  });

  test('la position est effacée', () async {
    await nettoyerTracesDuCompte(prefs: prefs, stockage: stockage);
    expect(prefs.getDouble(kLatitudeKey), isNull);
    expect(prefs.getDouble(kLongitudeKey), isNull);
  });

  test('le suivant sur ce téléphone est un visiteur', () async {
    await nettoyerTracesDuCompte(prefs: prefs, stockage: stockage);
    expect(PorteeCompte.lire(prefs), PorteeCompte.invite);
    expect(PorteeCompte.changements.value, 1);
  });

  test(
    'AUCUNE PERTE : panier, favoris et comptes mémorisés restent en place',
    () async {
      await nettoyerTracesDuCompte(prefs: prefs, stockage: stockage);

      // Le compte retrouve son panier et ses coups de cœur en revenant : ils
      // sont seulement cessés d'être visibles.
      expect(prefs.getString('panier_items.42'), isNotNull);
      expect(prefs.getString('saambiz.favoris.produits.42'), isNotNull);
      // L'écran de choix de compte continue de le proposer.
      expect(await stockage.read(key: 'comptes_memorises'), isNotNull);
      // Et l'autorisation de localisation reste acquise.
      expect(prefs.getBool(kLocalisationDemandeeKey), isTrue);
    },
  );

  test('appelée sur un téléphone déjà propre, elle ne se plaint pas', () async {
    FlutterSecureStorage.setMockInitialValues({});
    SharedPreferences.setMockInitialValues({});
    final vierge = await SharedPreferences.getInstance();
    await nettoyerTracesDuCompte(
      prefs: vierge,
      stockage: const FlutterSecureStorage(),
    );
    expect(PorteeCompte.lire(vierge), PorteeCompte.invite);
  });
}

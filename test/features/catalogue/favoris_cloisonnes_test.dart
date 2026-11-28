import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:saambiz/core/services/portee_compte.dart';
import 'package:saambiz/features/catalogue/data/favoris_produits.dart';
import 'package:saambiz/features/catalogue/data/produit_catalogue.dart';
import 'package:shared_preferences/shared_preferences.dart';

ProduitCatalogue _produit(String id) => ProduitCatalogue(
  id: id,
  nom: 'Boubou $id',
  prix: 15000,
  image: '',
  vendeurId: 'v1',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    await GetIt.I.reset();
    GetIt.I.registerSingleton<SharedPreferences>(prefs);
    await PorteeCompte.definir(prefs, null);
    FavorisProduits.relire();
  });

  test(
    'les coups de cœur d’un compte ne se montrent pas au compte suivant',
    () async {
      await PorteeCompte.definir(prefs, '42');
      FavorisProduits.relire();
      await FavorisProduits.basculer(_produit('p1'));
      expect(FavorisProduits.contient('p1'), isTrue);

      // Mamadou prend le téléphone.
      await PorteeCompte.definir(prefs, '7');
      expect(FavorisProduits.liste.value, isEmpty);
      expect(FavorisProduits.contient('p1'), isFalse);

      // Aïssatou revient : son cœur est toujours là.
      await PorteeCompte.definir(prefs, '42');
      expect(FavorisProduits.contient('p1'), isTrue);
    },
  );

  test('chaque compte garde sa propre liste, sous sa propre clé', () async {
    await PorteeCompte.definir(prefs, '42');
    FavorisProduits.relire();
    await FavorisProduits.basculer(_produit('p1'));

    await PorteeCompte.definir(prefs, '7');
    await FavorisProduits.basculer(_produit('p2'));

    expect(prefs.getString('${FavorisProduits.cleBase}.42'), contains('p1'));
    expect(prefs.getString('${FavorisProduits.cleBase}.7'), contains('p2'));
    // Plus rien sous l'ancienne clé globale.
    expect(prefs.getString(FavorisProduits.cleBase), isNull);
  });
}

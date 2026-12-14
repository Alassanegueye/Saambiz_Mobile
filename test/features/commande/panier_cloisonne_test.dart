import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/core/services/portee_compte.dart';
import 'package:saambiz/features/commande/data/models/panier_item.dart';
import 'package:saambiz/features/commande/data/services/panier_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

PanierItem _article(String id) => PanierItem(
  produitId: id,
  nom: 'Produit $id',
  prix: 2500,
  image: '',
  vendeurId: 'v1',
  vendeurNom: 'Chez Aïssatou',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    PorteeCompte.changements.value = 0;
  });

  test('le panier d’un compte ne se montre pas au compte suivant, et il le '
      'retrouve en revenant', () async {
    // Aïssatou remplit son panier.
    await PorteeCompte.definir(prefs, '42');
    final panier = PanierService(prefs: prefs);
    await panier.ajouter(_article('p1'));
    await panier.ajouter(_article('p2'));
    expect(panier.nombreArticles, 2);

    // Mamadou prend le téléphone : il ne doit rien voir d'Aïssatou.
    await PorteeCompte.definir(prefs, '7');
    expect(panier.items, isEmpty);
    expect(panier.nombreArticles, 0);

    // Il met un seul produit ; le panier d'Aïssatou reste à part.
    await panier.ajouter(_article('p3'));
    expect(panier.nombreArticles, 1);

    // Aïssatou revient : son panier est intact, à l'article près.
    await PorteeCompte.definir(prefs, '42');
    expect(panier.items.map((e) => e.produitId), ['p1', 'p2']);
    expect(panier.nombreArticles, 2);
  });

  test(
    'la déconnexion ne détruit pas le panier, elle change de portée',
    () async {
      await PorteeCompte.definir(prefs, '42');
      final panier = PanierService(prefs: prefs);
      await panier.ajouter(_article('p1'));

      // Déconnexion : la portée redevient « invité ».
      await PorteeCompte.definir(prefs, null);
      expect(panier.items, isEmpty);

      // Le panier d'Aïssatou est toujours sur l'appareil, sous sa clé.
      expect(prefs.getString('${PanierService.cleBase}.42'), isNotNull);

      await PorteeCompte.definir(prefs, '42');
      expect(panier.items.map((e) => e.produitId), ['p1']);
    },
  );

  test(
    'le visiteur a son propre panier, qu’il garde en se connectant',
    () async {
      final panier = PanierService(prefs: prefs);
      await panier.ajouter(_article('p1'));
      expect(prefs.getString('${PanierService.cleBase}.invite'), isNotNull);

      await PorteeCompte.definir(prefs, '42');
      expect(panier.items, isEmpty);
      await PorteeCompte.definir(prefs, null);
      expect(panier.items.map((e) => e.produitId), ['p1']);
    },
  );

  test('la sélection pour la commande repart à zéro au changement', () async {
    await PorteeCompte.definir(prefs, '42');
    final panier = PanierService(prefs: prefs);
    await panier.ajouter(_article('p1'));
    panier.basculer(panier.items.first.cle);
    expect(panier.selectionVide, isFalse);

    await PorteeCompte.definir(prefs, '7');
    expect(panier.selectionVide, isTrue);
  });
}

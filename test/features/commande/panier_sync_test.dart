import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/core/services/portee_compte.dart';
import 'package:saambiz/features/commande/data/datasources/panier_remote_datasource.dart';
import 'package:saambiz/features/commande/data/models/panier_item.dart';
import 'package:saambiz/features/commande/data/services/panier_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/dio_espion.dart';

/// Le panier rattaché au compte.
///
/// ## Ce que ces tests protègent
///
/// Le panier du téléphone reste la source d'affichage : il se montre tout de
/// suite, même sans réseau, et c'est lui qui impose son contenu au compte. Le
/// serveur n'est pas un arbitre, c'est une copie — celle qu'on retrouve après
/// un changement d'appareil ou une réinstallation.
///
/// Trois façons de trahir le client se cachent là, et chacune a son test :
///
///  1. **Envoyer à chaque geste.** Monter une quantité de 1 à 5 avec le bouton
///     « + », c'est quatre enregistrements en deux secondes, donc quatre
///     requêtes dont trois pour des états que personne n'a vus — sur une
///     connexion sénégalaise, payée au mégaoctet.
///  2. **Laisser une panne réseau abîmer le panier.** Hors ligne, jeton
///     expiré, serveur indisponible : le panier local doit rester intact.
///  3. **Effacer le panier sur une réponse qu'on n'a pas comprise.** Le
///     rapprochement REMPLACE le panier local par ce que le serveur rend. Une
///     réponse illisible rendue comme « panier vide » viderait le panier du
///     client.

/// Un peu plus que le délai de regroupement, pour laisser partir l'envoi.
final _apresLeDelai =
    PanierService.delaiEnvoi + const Duration(milliseconds: 150);

PanierItem _article(
  String id, {
  int quantite = 1,
  Map<String, String> options = const {},
}) => PanierItem(
  produitId: id,
  nom: 'Produit $id',
  prix: 2500,
  image: '',
  vendeurId: 'v1',
  vendeurNom: 'Chez Aïssatou',
  options: options,
  quantite: quantite,
);

/// Ce que le backend rend : `{ success, message, data: { items, ... } }`.
Map<String, dynamic> _reponsePanier(List<Map<String, dynamic>> items) => {
  'success': true,
  'message': 'Panier chargé.',
  'data': {
    'items': items,
    'indisponibles': const [],
    'nombreArticles': items.fold<int>(0, (s, i) => s + (i['quantite'] as int)),
    'total': 0,
  },
};

Map<String, dynamic> _ligne(String id, int quantite) => {
  'cle': id,
  'produitId': id,
  'nom': 'Produit $id',
  'prix': 2500,
  'image': '',
  'vendeurId': 'v1',
  'vendeurNom': 'Chez Aïssatou',
  'quantite': quantite,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;
  late DioEspion espion;
  late PanierRemoteDataSource distant;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    PorteeCompte.changements.value = 0;
    espion = DioEspion();
    distant = PanierRemoteDataSource(dioDeTest(espion));
  });

  // ───────────────────────────────────────────────────────────────────────────
  //  Le regroupement des envois
  // ───────────────────────────────────────────────────────────────────────────

  test(
    'plusieurs gestes rapprochés ne font qu’un seul envoi, avec l’état final',
    () async {
      await PorteeCompte.definir(prefs, '42');
      espion.repond(_reponsePanier([_ligne('p1', 3)]));
      final panier = PanierService(prefs: prefs, distant: distant);
      addTearDown(panier.dispose);

      // Le client monte la quantité à coups de « + ».
      await panier.ajouter(_article('p1'));
      await panier.changerQuantite('p1', 2);
      await panier.changerQuantite('p1', 3);

      // Rien n'est encore parti : l'affichage, lui, est déjà à jour.
      expect(espion.requetes, isEmpty);
      expect(panier.nombreArticles, 3);

      await Future<void>.delayed(_apresLeDelai);

      // Un seul envoi, et il porte l'état final — pas les trois états
      // intermédiaires.
      expect(espion.requetes, hasLength(1));
      expect(espion.appel, 'PUT /panier');
      final items = (espion.corpsEnvoye['items'] as List).cast<Map>();
      expect(items, hasLength(1));
      expect(items.first['quantite'], 3);
    },
  );

  test(
    'l’envoi ne transmet que ce que le serveur a besoin de savoir',
    () async {
      // Ni nom, ni prix, ni photo : un panier n'est pas une commande, et le
      // serveur relit tout cela sur le produit. Les envoyer laisserait croire
      // qu'ils font foi.
      await PorteeCompte.definir(prefs, '42');
      espion.repond(_reponsePanier([_ligne('p1', 1)]));
      final panier = PanierService(prefs: prefs, distant: distant);
      addTearDown(panier.dispose);

      await panier.ajouter(_article('p1', options: const {'Taille': 'XL'}));
      await panier.envoyerMaintenant();

      final ligne = (espion.corpsEnvoye['items'] as List).first as Map;
      expect(ligne.keys.toSet(), {'produitId', 'quantite', 'options'});
      expect(ligne['options'], {'Taille': 'XL'});
    },
  );

  test('l’envoi immédiat annule celui qui était programmé', () async {
    // Appelé quand l'application passe en arrière-plan : le minuteur ne
    // survit pas forcément à la mise en veille, et le dernier geste du client
    // serait perdu pour le compte.
    await PorteeCompte.definir(prefs, '42');
    espion.repond(_reponsePanier([_ligne('p1', 1)]));
    final panier = PanierService(prefs: prefs, distant: distant);
    addTearDown(panier.dispose);

    await panier.ajouter(_article('p1'));
    await panier.envoyerMaintenant();
    expect(espion.requetes, hasLength(1));

    await Future<void>.delayed(_apresLeDelai);
    expect(
      espion.requetes,
      hasLength(1),
      reason: 'le minuteur devait être annulé',
    );
  });

  test('vider le panier ici le vide aussi sur le compte', () async {
    // Sans cela le panier réapparaît au prochain changement d'appareil, ce
    // qui est exactement le contraire du but.
    await PorteeCompte.definir(prefs, '42');
    espion.repond(_reponsePanier(const []));
    final panier = PanierService(prefs: prefs, distant: distant);
    addTearDown(panier.dispose);

    await panier.ajouter(_article('p1'));
    await panier.vider();
    await Future<void>.delayed(_apresLeDelai);

    expect(espion.appel, 'PUT /panier');
    expect(espion.corpsEnvoye['items'], isEmpty);
  });

  // ───────────────────────────────────────────────────────────────────────────
  //  Le mode visiteur
  // ───────────────────────────────────────────────────────────────────────────

  test('sans compte, rien ne part : le panier vit sur l’appareil', () async {
    final panier = PanierService(prefs: prefs, distant: distant);
    addTearDown(panier.dispose);

    await panier.ajouter(_article('p1'));
    await panier.changerQuantite('p1', 4);
    await panier.envoyerMaintenant();
    await Future<void>.delayed(_apresLeDelai);

    expect(espion.requetes, isEmpty);
    // Et le panier du visiteur fonctionne comme avant.
    expect(panier.nombreArticles, 4);
  });

  test('sans compte, le rapprochement ne fait rien', () async {
    final panier = PanierService(prefs: prefs, distant: distant);
    addTearDown(panier.dispose);

    await panier.ajouter(_article('p1'));
    expect(await panier.rapprocherAvecLeCompte(), isFalse);
    expect(espion.requetes, isEmpty);
    expect(panier.nombreArticles, 1);
  });

  test('sans serveur du tout, le panier reste celui d’avant', () async {
    // `distant` est nul en mode hors ligne et dans les tests existants : tout
    // ce qui précède doit continuer de fonctionner sur le seul stockage local.
    await PorteeCompte.definir(prefs, '42');
    final panier = PanierService(prefs: prefs);
    addTearDown(panier.dispose);

    await panier.ajouter(_article('p1'));
    await panier.envoyerMaintenant();
    expect(await panier.rapprocherAvecLeCompte(), isFalse);
    expect(panier.nombreArticles, 1);
  });

  test('un changement de compte annule l’envoi programmé', () async {
    // L'envoi viserait le compte qu'on vient de quitter, avec le panier de
    // celui qu'on vient d'ouvrir : le panier d'Aïssatou irait chez Mamadou.
    await PorteeCompte.definir(prefs, '42');
    final panier = PanierService(prefs: prefs, distant: distant);
    addTearDown(panier.dispose);

    await panier.ajouter(_article('p1'));
    await PorteeCompte.definir(prefs, '7');
    await Future<void>.delayed(_apresLeDelai);

    expect(espion.requetes, isEmpty);
  });

  // ───────────────────────────────────────────────────────────────────────────
  //  Le rapprochement à la connexion
  // ───────────────────────────────────────────────────────────────────────────

  test(
    'à la connexion, le panier du compte et celui du téléphone se rejoignent',
    () async {
      await PorteeCompte.definir(prefs, '42');
      final panier = PanierService(prefs: prefs, distant: distant);
      addTearDown(panier.dispose);

      await panier.ajouter(_article('p1', quantite: 2));
      // Le serveur garde le maximum de chaque ligne et ajoute ce qu'il avait.
      espion.repond(_reponsePanier([_ligne('p1', 3), _ligne('p2', 1)]));

      expect(await panier.rapprocherAvecLeCompte(), isTrue);
      expect(espion.appel, 'POST /panier/fusion');
      expect(panier.items.map((e) => e.produitId), ['p1', 'p2']);
      expect(panier.items.first.quantite, 3);

      // Et c'est écrit sur l'appareil : une relance de l'application le retrouve.
      final relu = PanierService(prefs: prefs);
      addTearDown(relu.dispose);
      expect(relu.nombreArticles, 4);
    },
  );

  test(
    'le rapprochement ne renvoie pas au serveur ce qu’il vient de rendre',
    () async {
      // Un envoi déclenché ici réécrirait la copie du serveur à partir d'une
      // copie qui en vient : un aller-retour pour rien, et une occasion de
      // perdre ce que le serveur avait en plus.
      await PorteeCompte.definir(prefs, '42');
      final panier = PanierService(prefs: prefs, distant: distant);
      addTearDown(panier.dispose);

      await panier.ajouter(_article('p1'));
      espion.repond(_reponsePanier([_ligne('p1', 1)]));
      await panier.rapprocherAvecLeCompte();
      await Future<void>.delayed(_apresLeDelai);

      expect(espion.requetes, hasLength(1));
    },
  );

  test('le rapprochement oublie les lignes cochées qui ont disparu', () async {
    // La sélection désigne des lignes par leur clé. Une clé qui n'existe plus
    // ferait compter à l'écran des articles absents, et valider une commande
    // vide.
    await PorteeCompte.definir(prefs, '42');
    final panier = PanierService(prefs: prefs, distant: distant);
    addTearDown(panier.dispose);

    await panier.ajouter(_article('p1'));
    await panier.ajouter(_article('p2'));
    panier.basculer('p1');
    panier.basculer('p2');
    expect(panier.nombreSelectionnes, 2);

    // p1 a été retiré de la vente : le serveur ne le rend plus.
    espion.repond(_reponsePanier([_ligne('p2', 1)]));
    await panier.rapprocherAvecLeCompte();

    expect(panier.selection.map((e) => e.produitId), ['p2']);
    expect(panier.nombreSelectionnes, 1);
  });

  // ───────────────────────────────────────────────────────────────────────────
  //  Les pannes
  // ───────────────────────────────────────────────────────────────────────────

  test(
    'un envoi raté laisse le panier intact et ne remonte pas d’erreur',
    () async {
      await PorteeCompte.definir(prefs, '42');
      espion.repondErreur(
        503,
        corps: {'success': false, 'message': 'Service indisponible.'},
      );
      final panier = PanierService(prefs: prefs, distant: distant);
      addTearDown(panier.dispose);

      await panier.ajouter(_article('p1', quantite: 2));
      // N'échoue jamais bruyamment : une synchronisation ratée ne doit pas
      // interrompre des courses.
      await expectLater(panier.envoyerMaintenant(), completes);
      expect(panier.nombreArticles, 2);
    },
  );

  test('un rapprochement raté rend false et ne touche pas au panier', () async {
    await PorteeCompte.definir(prefs, '42');
    final panier = PanierService(prefs: prefs, distant: distant);
    addTearDown(panier.dispose);

    await panier.ajouter(_article('p1', quantite: 2));
    espion.repondErreur(
      401,
      corps: {'success': false, 'message': 'Jeton expiré.'},
    );

    expect(await panier.rapprocherAvecLeCompte(), isFalse);
    expect(panier.nombreArticles, 2);
    expect(panier.items.single.produitId, 'p1');
  });

  test('une réponse illisible n’efface pas le panier du client', () async {
    // LE piège de cette fonctionnalité. Le rapprochement REMPLACE le panier
    // local par ce qu'il reçoit : une réponse 200 sans `items` — portail
    // captif, page d'erreur, enveloppe changée — rendue comme « panier vide »
    // viderait le panier du client sans un mot.
    await PorteeCompte.definir(prefs, '42');
    final panier = PanierService(prefs: prefs, distant: distant);
    addTearDown(panier.dispose);

    await panier.ajouter(_article('p1', quantite: 2));
    espion.repond({'success': true, 'message': 'Bienvenue sur le portail'});

    expect(await panier.rapprocherAvecLeCompte(), isFalse);
    expect(panier.nombreArticles, 2);
  });

  test('un panier vide, lui, est une réponse valable', () async {
    // À distinguer de la précédente : `items: []` veut dire « le compte n'a
    // rien, ou plus rien d'achetable ». Là, vider est le bon comportement.
    await PorteeCompte.definir(prefs, '42');
    final panier = PanierService(prefs: prefs, distant: distant);
    addTearDown(panier.dispose);

    await panier.ajouter(_article('p1'));
    espion.repond(_reponsePanier(const []));

    expect(await panier.rapprocherAvecLeCompte(), isTrue);
    expect(panier.estVide, isTrue);
  });

  test('une ligne sans produit est ignorée, le reste passe', () async {
    await PorteeCompte.definir(prefs, '42');
    final panier = PanierService(prefs: prefs, distant: distant);
    addTearDown(panier.dispose);

    espion.repond({
      'success': true,
      'data': {
        'items': [
          _ligne('p1', 1),
          const {'nom': 'ligne abîmée', 'quantite': 1},
          'texte',
        ],
      },
    });

    expect(await panier.rapprocherAvecLeCompte(), isTrue);
    expect(panier.items.map((e) => e.produitId), ['p1']);
  });
}

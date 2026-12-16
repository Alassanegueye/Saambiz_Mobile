import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/features/catalogue/data/produit_catalogue.dart';
import 'package:saambiz/features/categories/data/couleur_produit.dart';
import 'package:saambiz/features/categories/data/nuancier.dart';
import 'package:saambiz/features/commande/data/models/panier_item.dart';

/// Les couleurs d'un produit, du serveur jusqu'au panier.
///
/// Trois formes coexistent en base et doivent toutes se lire : les objets du
/// nuancier, un nom seul hérité de l'ancien champ texte, et une chaîne d'un
/// produit plus ancien encore. Un produit qui n'a jamais eu de couleur ne doit
/// rien perdre au passage.
void main() {
  group('Lecture d’une valeur de couleurs', () {
    test('lit les objets du nuancier', () {
      final c = CouleurProduit.liste([
        {'code': '#e67e22', 'nom': 'Terracotta'},
        {'code': '#f5f0e1', 'nom': 'Écru'},
      ]);
      expect(c.map((x) => x.nom), ['Terracotta', 'Écru']);
      expect(c.first.couleur, const Color(0xFFE67E22));
    });

    test('garde un nom hérité de l’ancien champ texte, sans teinte', () {
      // « blanc orange bleu », tapé d'une traite avant le nuancier. Le perdre
      // viderait la fiche d'un vendeur qui n'a rien demandé.
      final c = CouleurProduit.liste(['blanc orange bleu']);
      expect(c.single.nom, 'blanc orange bleu');
      expect(c.single.couleur, isNull);
    });

    test('découpe une chaîne unique sur les virgules', () {
      final c = CouleurProduit.liste('Noir, Blanc');
      expect(c.map((x) => x.nom), ['Noir', 'Blanc']);
    });

    test('écarte un code illisible plutôt que de peindre au hasard', () {
      // Une couleur inventée ne doit pas devenir une pastille : mieux vaut le
      // nom seul qu'une teinte que le vendeur n'a pas choisie.
      final c = CouleurProduit.liste([
        {'code': 'bleu', 'nom': 'Bleu'},
      ]);
      expect(c.single.code, isNull);
      expect(c.single.nom, 'Bleu');
    });

    test('écarte une couleur sans nom', () {
      // Une pastille anonyme ne se choisit pas et ne partirait nulle part
      // dans la commande.
      final c = CouleurProduit.liste([
        {'code': '#000000'},
        {'code': '#ffffff', 'nom': 'Blanc'},
      ]);
      expect(c.map((x) => x.nom), ['Blanc']);
    });

    test('ne rend rien pour un produit sans couleurs', () {
      expect(CouleurProduit.liste(null), isEmpty);
      expect(CouleurProduit.liste(''), isEmpty);
      expect(CouleurProduit.liste([]), isEmpty);
    });

    test('renvoie au serveur exactement ce qu’il attend', () {
      expect(const CouleurProduit(code: '#000000', nom: 'Noir').toJson(), {
        'code': '#000000',
        'nom': 'Noir',
      });
      // Sans code, la clé n'est pas envoyée du tout : un `null` ferait
      // échouer la validation côté serveur.
      expect(const CouleurProduit(nom: 'Bleu').toJson(), {'nom': 'Bleu'});
    });

    test('ne retient pas deux fois la même teinte', () {
      const liste = [CouleurProduit(code: '#000000', nom: 'Noir')];
      expect(
        CouleurProduit.dejaChoisie(
          liste,
          const CouleurProduit(code: '#000000', nom: 'Ébène'),
        ),
        isTrue,
      );
      expect(
        CouleurProduit.dejaChoisie(
          liste,
          const CouleurProduit(code: '#ffffff', nom: 'Blanc'),
        ),
        isFalse,
      );
    });
  });

  group('Nuancier', () {
    test('est le même que celui du serveur', () {
      // Les deux fichiers se modifient ensemble. Si ce compte change ici sans
      // changer dans `Saambiz_Back/src/utils/nuancier.js`, le vendeur sur
      // téléphone et le vendeur sur ordinateur ne verront pas les mêmes
      // teintes.
      expect(nuancier.length, 25);
      expect(nuancier.first.code, '#000000');
      expect(nuancier.last.nom, 'Écru');
    });

    test('ne porte que des codes lisibles', () {
      for (final t in nuancier) {
        expect(couleurDeCode(t.code), isNotNull, reason: t.nom);
      }
    });

    test('refuse ce qui n’est pas un code hexadécimal', () {
      for (final mauvais in ['', 'bleu', '#fff', '#12345', '#zzzzzz', null]) {
        expect(couleurDeCode(mauvais), isNull, reason: '$mauvais');
      }
    });

    test('retrouve un nom par son code, et l’inverse', () {
      expect(nomDuCode('#E67E22'), 'Orange');
      expect(codeDuNom('ECRU'), '#f5f0e1');
      expect(codeDuNom('Écru'), '#f5f0e1');
      expect(codeDuNom('Terracotta'), isNull);
    });

    test('suggère la teinte connue la plus proche', () {
      expect(nomSuggere('#000003'), 'Noir');
      expect(nomSuggere('#fffffe'), 'Blanc');
    });
  });

  group('Ce que l’acheteur reçoit', () {
    test('aligne les teintes sur les valeurs, rang par rang', () {
      final o = OptionProduit.fromJson({
        'cle': 'couleurs',
        'libelle': 'Couleurs',
        'valeurs': ['Terracotta', 'Écru'],
        'teintes': ['#e67e22', '#f5f0e1'],
      });
      expect(o.teinteDe(0), '#e67e22');
      expect(o.teinteDe(1), '#f5f0e1');
    });

    test('ignore des teintes désalignées plutôt que de peindre faux', () {
      // Deux listes de longueurs différentes ne peuvent plus être lues
      // ensemble : aucune pastille vaut mieux qu'une pastille décalée.
      final o = OptionProduit.fromJson({
        'cle': 'couleurs',
        'valeurs': ['Noir', 'Blanc'],
        'teintes': ['#000000'],
      });
      expect(o.teintes, isEmpty);
      expect(o.teinteDe(0), isNull);
    });

    test('supporte un serveur qui n’envoie pas encore les teintes', () {
      final o = OptionProduit.fromJson({
        'cle': 'tailles',
        'valeurs': ['S', 'M'],
      });
      expect(o.valeurs, ['S', 'M']);
      expect(o.teinteDe(0), isNull);
    });

    test('reconnaît les couleurs par la clé, pas par le libellé', () {
      // Le libellé vient de la catégorie et l'administrateur peut le
      // réécrire ; la clé, elle, ne bouge pas.
      final p = ProduitCatalogue.fromJson({
        'id': '1',
        'nom': 'Boubou',
        'prix': 45000,
        'options': [
          {
            'cle': 'couleurs',
            'libelle': 'Teintes de la saison',
            'valeurs': ['Ocre'],
            'teintes': ['#f2b705'],
          },
          {
            'cle': 'tailles',
            'libelle': 'Tailles',
            'valeurs': ['L'],
          },
        ],
      });
      expect(p.couleurs.map((c) => c.nom), ['Ocre']);
      expect(p.couleurs.single.couleur, const Color(0xFFF2B705));
    });
  });

  group('Du choix au panier', () {
    PanierItem item(Map<String, String> options) => PanierItem(
      produitId: '1',
      nom: 'Boubou',
      prix: 45000,
      image: '',
      vendeurId: 'v1',
      vendeurNom: 'Saïda',
      options: options,
      quantite: 1,
    );

    test('le panier retient le NOM de la couleur', () {
      // C'est ce texte qui fait foi entre l'acheteur et le vendeur, et il
      // doit tenir même si le nuancier change un jour.
      final i = item({'Tailles': 'L', 'Couleurs': 'Écru'});
      expect(i.options['Couleurs'], 'Écru');
      expect(i.libelleOptions, contains('Couleurs : Écru'));
    });

    test('deux couleurs d’un même produit font deux lignes', () {
      expect(item({'Couleurs': 'Noir'}).cle, isNot(item({'Couleurs': 'Blanc'}).cle));
    });

    test('retrouve la pastille à partir du nom', () {
      expect(item({'Couleurs': 'Écru'}).teinteChoisie, '#f5f0e1');
      expect(item({'couleur': 'Noir'}).teinteChoisie, '#000000');
    });

    test('n’invente pas de pastille pour un nom libre', () {
      // « Terracotta » est le nom du vendeur, pas une teinte du nuancier : la
      // ligne du panier l'affiche en toutes lettres, sans carré de couleur.
      expect(item({'Couleurs': 'Terracotta'}).teinteChoisie, isNull);
      expect(item({'Tailles': 'L'}).teinteChoisie, isNull);
    });
  });
}

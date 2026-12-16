/// Le stock par déclinaison, côté application.
///
/// ── POURQUOI CES RÈGLES SONT TESTÉES DEUX FOIS, ICI ET SUR LE SERVEUR ──
///
/// Le serveur refuse de toute façon une vente au-delà du stock d'une
/// déclinaison : c'est lui qui fait foi. Mais son refus arrive au PAIEMENT,
/// quand le client a déjà choisi sa livraison et saisi son adresse. La fiche
/// doit pouvoir dire « plus de XL » avant, et pour cela elle rapproche un
/// choix d'une déclinaison exactement comme le serveur le fait.
///
/// Les deux règles doivent donc rendre la même chose. Ce fichier est le
/// jumeau de `tests/unitaires/variantesProduit.test.js` : si l'un change,
/// l'autre aussi.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/features/catalogue/data/produit_catalogue.dart';
import 'package:saambiz/features/catalogue/data/variante_produit.dart';

void main() {
  group('Normalisation', () {
    test('rend « Écru » et « ecru » comparables', () {
      expect(normaliserValeur('Écru'), 'ecru');
      expect(normaliserValeur('  ÉCRU '), 'ecru');
      expect(normaliserValeur('Bleu   nuit'), 'bleu nuit');
    });

    test('ne rend rien pour le vide', () {
      expect(normaliserValeur(null), '');
      expect(normaliserValeur('   '), '');
    });
  });

  group('Signature', () {
    test('signe les valeurs triées, et pas les clés', () {
      // Le panier garde les LIBELLÉS (« Tailles »), les attributs les CLÉS
      // (« tailles ») : signer les clés empêcherait de rapprocher les deux.
      expect(signatureDe({'tailles': 'M', 'couleurs': 'Écru'}), 'ecru|m');
      expect(signatureDe({'Couleurs': 'ecru', 'Tailles': 'm'}), 'ecru|m');
    });
  });

  group('Retrouver la déclinaison d\'un choix', () {
    final variantes = [
      const VarianteProduit(
        id: 'v1',
        combinaison: {'tailles': 'M', 'couleurs': 'Écru'},
        quantite: 4,
      ),
      const VarianteProduit(
        id: 'v2',
        combinaison: {'tailles': 'XL', 'couleurs': 'Rouge'},
        quantite: 0,
      ),
    ];

    test('rapproche les libellés du choix des clés du produit', () {
      final trouvee = resoudreVariante(variantes, {
        'Tailles': 'M',
        'Couleurs': 'Écru',
      });
      expect(trouvee?.id, 'v1');
    });

    test('se moque de la casse et des accents', () {
      expect(resoudreVariante(variantes, {'t': 'xl', 'c': 'rouge'})?.id, 'v2');
    });

    test('ne rend rien tant que le choix est incomplet', () {
      // C'est ce qui empêche la fiche d'annoncer « plus de stock » alors que
      // le client n'a choisi que la taille.
      expect(resoudreVariante(variantes, {'Tailles': 'M'}), isNull);
    });

    test('ne rend rien pour une combinaison qui n\'existe pas', () {
      expect(
        resoudreVariante(variantes, {'Tailles': 'S', 'Couleurs': 'Écru'}),
        isNull,
      );
    });

    test('accepte un choix plus précis que la déclinaison', () {
      // Le vendeur ne suit que les tailles ; le client a aussi pris une
      // couleur. Le choix tombe bien sur la taille.
      const parTaille = [
        VarianteProduit(id: 'tM', combinaison: {'tailles': 'M'}, quantite: 2),
      ];
      expect(
        resoudreVariante(parTaille, {'Tailles': 'M', 'Couleurs': 'Écru'})?.id,
        'tM',
      );
    });

    test('préfère la déclinaison la plus précise', () {
      const melange = [
        VarianteProduit(
          id: 'large',
          combinaison: {'tailles': 'M'},
          quantite: 9,
        ),
        VarianteProduit(
          id: 'precise',
          combinaison: {'tailles': 'M', 'couleurs': 'Écru'},
          quantite: 0,
        ),
      ];
      expect(
        resoudreVariante(melange, {'Tailles': 'M', 'Couleurs': 'Écru'})?.id,
        'precise',
      );
    });

    test('départage deux déclinaisons aussi précises de façon stable', () {
      const ambigu = [
        VarianteProduit(
          id: 'b',
          combinaison: {'couleurs': 'Rouge'},
          quantite: 1,
        ),
        VarianteProduit(id: 'a', combinaison: {'tailles': 'M'}, quantite: 1),
      ];
      final une = resoudreVariante(ambigu, {'T': 'M', 'C': 'Rouge'});
      final deux = resoudreVariante(ambigu.reversed.toList(), {
        'T': 'M',
        'C': 'Rouge',
      });
      expect(une?.id, deux?.id);
    });

    test('ne rend rien quand le produit n\'est pas décliné', () {
      expect(resoudreVariante(const [], {'Tailles': 'M'}), isNull);
    });
  });

  group('Lecture du serveur', () {
    test('lit une déclinaison, nom de couleur compris', () {
      final v = VarianteProduit.fromJson({
        'id': 'v1',
        'combinaison': {
          'tailles': 'M',
          'couleurs': {'code': '#f5f0e1', 'nom': 'Écru'},
        },
        'quantite': 3,
      });
      expect(v.combinaison, {'tailles': 'M', 'couleurs': 'Écru'});
      expect(v.libelle, 'M / Écru');
      expect(v.enRupture, isFalse);
    });

    test('écarte une déclinaison sans aucune valeur', () {
      // Elle correspondrait à tout : elle ne veut rien dire.
      final liste = VarianteProduit.liste([
        {'id': 'vide', 'combinaison': {}, 'quantite': 5},
        {
          'id': 'ok',
          'combinaison': {'tailles': 'M'},
          'quantite': 1,
        },
      ]);
      expect(liste.map((v) => v.id), ['ok']);
    });

    test('un serveur plus ancien n\'envoie rien, et rien ne casse', () {
      expect(VarianteProduit.liste(null), isEmpty);
      expect(lireStockParValeur(null), isEmpty);
    });

    test('le stock par valeur garde les noms affichés', () {
      expect(lireStockParValeur({'M': 4, 'XL': 0}), {'M': 4, 'XL': 0});
    });
  });

  group('La fiche produit', () {
    final produit = ProduitCatalogue.fromJson({
      'id': 'p1',
      'nom': 'Boubou wax',
      'prix': 15000,
      'stock': 6,
      'options': [
        {
          'cle': 'tailles',
          'libelle': 'Tailles',
          'valeurs': ['M', 'XL'],
        },
      ],
      'variantes': [
        {
          'id': 'v1',
          'combinaison': {'tailles': 'M'},
          'quantite': 6,
        },
        {
          'id': 'v2',
          'combinaison': {'tailles': 'XL'},
          'quantite': 0,
        },
      ],
      'stockParValeur': {'M': 6, 'XL': 0},
      'note': 4.6666,
      'nombreAvis': 3,
    });

    test('sait qu\'elle est déclinée', () {
      expect(produit.aDesVariantes, isTrue);
      expect(produit.variantes, hasLength(2));
    });

    test('barre la valeur épuisée, et elle seule', () {
      expect(produit.valeurEpuisee('XL'), isTrue);
      expect(produit.valeurEpuisee('M'), isFalse);
    });

    test('ne barre pas une valeur que le vendeur ne suit pas', () {
      // « L » n'est pas en rupture : il n'est pas suivi. Le barrer
      // reviendrait à refuser une vente que le vendeur peut honorer.
      expect(produit.valeurEpuisee('L'), isFalse);
      expect(produit.stockDe('L'), isNull);
    });

    test('rend la déclinaison du choix du client', () {
      expect(produit.varianteDe({'Tailles': 'XL'})?.enRupture, isTrue);
      expect(produit.varianteDe({'Tailles': 'M'})?.quantite, 6);
    });

    test('porte la note du produit, arrondie à l\'affichage', () {
      expect(produit.aDesAvis, isTrue);
      expect(produit.nombreAvis, 3);
      expect(produit.note.toStringAsFixed(1), '4.7');
    });

    test('un produit sans déclinaison ni avis se comporte comme avant', () {
      final simple = ProduitCatalogue.fromJson({
        'id': 'p2',
        'nom': 'Sac',
        'prix': 5000,
        'stock': 4,
      });
      expect(simple.aDesVariantes, isFalse);
      expect(simple.aDesAvis, isFalse);
      expect(simple.note, 0);
      expect(simple.stockParValeur, isEmpty);
      expect(simple.varianteDe(const {}), isNull);
    });
  });

  group('La matrice du formulaire vendeur', () {
    test('ne retient que les listes, couleurs réduites à leur nom', () {
      final valeurs = valeursDeclinables({
        'tailles': ['S', 'M'],
        'couleurs': [
          {'code': '#f5f0e1', 'nom': 'Écru'},
        ],
        'matiere': 'Coton',
      });
      expect(valeurs, {
        'tailles': ['S', 'M'],
        'couleurs': ['Écru'],
      });
    });

    test('croise les axes dans l\'ordre de saisie du vendeur', () {
      final combinaisons = combinaisonsDe({
        'tailles': ['S', 'M'],
        'couleurs': ['Écru'],
      });
      expect(combinaisons, [
        {'tailles': 'S', 'couleurs': 'Écru'},
        {'tailles': 'M', 'couleurs': 'Écru'},
      ]);
    });

    test('ne rend rien sans axe : il n\'y a rien à décliner', () {
      expect(combinaisonsDe(const {}), isEmpty);
    });

    test('s\'arrête au plafond plutôt que de rendre un tableur', () {
      final trop = combinaisonsDe({
        'a': List.generate(20, (i) => 'a$i'),
        'b': List.generate(20, (i) => 'b$i'),
      }, plafond: 100);
      expect(trop, hasLength(100));
    });

    test('la signature survit au changement d\'accent du vendeur', () {
      // C'est elle qui sert de clé aux quantités saisies : « ecru » devenu
      // « Écru » ne doit pas effacer ce que le vendeur vient de taper.
      expect(
        signatureDe({'couleurs': 'ecru'}),
        signatureDe({'couleurs': 'Écru'}),
      );
    });
  });
}

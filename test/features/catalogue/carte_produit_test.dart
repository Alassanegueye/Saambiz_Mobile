import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/features/catalogue/data/produit_catalogue.dart';
import 'package:saambiz/features/catalogue/presentation/widgets/produit_card.dart';

/// Les cartes produit réservaient d'office, sous le nom, une ligne pour la
/// note, une pour les pastilles de couleur et une pour le prix barré. Un
/// article sans avis, sans teintes et sans remise — la plupart — affichait
/// donc son prix une quarantaine de pixels sous son nom, un trou visible sur
/// l'accueil comme sur les promotions.
///
/// Ces lignes se décident maintenant pour la liste entière : réservées dès
/// qu'un seul produit en a besoin (les prix d'une rangée restent alignés),
/// absentes sinon (le prix se recolle au nom).
void main() {
  ProduitCatalogue produit({
    String nom = 'Ballon',
    double prix = 11000,
    double? prixPromo,
    int nombreAvis = 0,
    List<String> teintes = const [],
  }) => ProduitCatalogue(
    id: nom,
    nom: nom,
    prix: prix,
    prixPromo: prixPromo,
    nombreAvis: nombreAvis,
    note: nombreAvis > 0 ? 4.5 : 0,
    options: teintes.isEmpty
        ? const []
        : [
            OptionProduit(
              cle: 'couleurs',
              libelle: 'Couleurs',
              valeurs: teintes,
              teintes: List.filled(teintes.length, '#FF0000'),
            ),
          ],
  );

  group('LignesCarteProduit.pour', () {
    test('une liste ordinaire ne réserve aucune ligne', () {
      final lignes = LignesCarteProduit.pour([produit(), produit(nom: 'B')]);
      expect(lignes.note, isFalse);
      expect(lignes.couleurs, isFalse);
      expect(lignes.prixBarre, isFalse);
    });

    test('un seul produit noté réserve la ligne pour toute la liste', () {
      final lignes = LignesCarteProduit.pour([
        produit(),
        produit(nom: 'Noté', nombreAvis: 3),
        produit(nom: 'C'),
      ]);
      expect(lignes.note, isTrue, reason: 'sinon la note serait coupée');
      expect(lignes.couleurs, isFalse);
    });

    test('des teintes réservent la ligne des pastilles', () {
      final lignes = LignesCarteProduit.pour([
        produit(teintes: ['Rouge', 'Bleu']),
      ]);
      expect(lignes.couleurs, isTrue);
      expect(lignes.note, isFalse);
    });

    test('une option qui n’est pas une couleur ne réserve rien', () {
      final avecTaille = ProduitCatalogue(
        id: 'x',
        nom: 'Maillot',
        prix: 7000,
        options: const [
          OptionProduit(cle: 'tailles', libelle: 'Tailles', valeurs: ['M']),
        ],
      );
      expect(LignesCarteProduit.pour([avecTaille]).couleurs, isFalse);
    });

    test('une remise réserve la ligne du prix barré', () {
      final lignes = LignesCarteProduit.pour([
        produit(),
        produit(nom: 'Promo', prix: 2500, prixPromo: 2000),
      ]);
      expect(lignes.prixBarre, isTrue);
    });

    test('un « prix promo » plus cher que le prix ne barre rien', () {
      // Le prix barré vient de `prixBarre`, pas de la présence du champ.
      final lignes = LignesCarteProduit.pour([
        produit(prix: 2000, prixPromo: 2500),
      ]);
      expect(lignes.prixBarre, isFalse);
    });

    test('une liste vide ne réserve rien', () {
      final lignes = LignesCarteProduit.pour(const <ProduitCatalogue>[]);
      expect(lignes.note, isFalse);
      expect(lignes.couleurs, isFalse);
      expect(lignes.prixBarre, isFalse);
    });

    test('sans liste connue, les trois lignes restent réservées', () {
      expect(LignesCarteProduit.toutes.note, isTrue);
      expect(LignesCarteProduit.toutes.couleurs, isTrue);
      expect(LignesCarteProduit.toutes.prixBarre, isTrue);
    });
  });

  group('hauteurCarteProduit', () {
    test('une liste ordinaire gagne la place des trois lignes', () {
      final nue = LignesCarteProduit.pour([produit()]);
      final gain =
          LignesCarteProduit.toutes.hauteurTexte - nue.hauteurTexte;
      expect(gain, greaterThanOrEqualTo(30));
    });

    test('la ligne du prix laisse la place au bouton « + »', () {
      // Sans prix barré, la ligne du prix (21) est plus courte que le bouton
      // d'ajout (30) : c'est le bouton qui commande, sinon il déborderait.
      final nue = LignesCarteProduit.pour([produit()]);
      expect(nue.hauteurTexte, 8 + 35 + 32 + 4);
    });

    test('la hauteur se déduit de la largeur, la photo étant carrée', () {
      final lignes = LignesCarteProduit.pour([produit()]);
      expect(
        hauteurCarteProduit(150, lignes: lignes),
        150 + lignes.hauteurTexte,
      );
      expect(
        hauteurCarteProduit(150, lignes: lignes, surFond: true),
        150 + lignes.hauteurTexte + 10,
      );
    });
  });

  group('ProduitCard', () {
    Future<void> poser(
      WidgetTester tester,
      ProduitCatalogue p,
      LignesCarteProduit lignes,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 160,
              height: hauteurCarteProduit(160, lignes: lignes),
              child: ProduitCard(produit: p, lignes: lignes),
            ),
          ),
        ),
      );
    }

    testWidgets('le prix se recolle au nom quand rien n’est réservé', (
      tester,
    ) async {
      final p = produit();
      await poser(tester, p, LignesCarteProduit.pour([p]));
      final basDuNom = tester.getBottomLeft(find.text('Ballon')).dy;
      final hautDuPrix = tester
          .getTopLeft(find.byType(PrixTexte).first)
          .dy;
      // Plus rien entre les deux : seule reste la seconde ligne de nom,
      // réservée à l'intérieur du bloc du nom.
      expect(hautDuPrix - basDuNom, lessThan(5));
    });

    testWidgets('les lignes réservées écartent le prix d’autant', (
      tester,
    ) async {
      final p = produit();
      await poser(tester, p, LignesCarteProduit.toutes);
      final basDuNom = tester.getBottomLeft(find.text('Ballon')).dy;
      final hautDuPrix = tester
          .getTopLeft(find.byType(PrixTexte).first)
          .dy;
      // La note (15) et les pastilles (16), vides mais réservées : c'est le
      // trou que les captures montraient.
      expect(hautDuPrix - basDuNom, 31);
    });

    testWidgets('aucune carte ne déborde de la hauteur annoncée', (
      tester,
    ) async {
      final liste = [
        produit(),
        produit(nom: 'Noté', nombreAvis: 12),
        produit(nom: 'Promo', prix: 2500, prixPromo: 2000),
        produit(nom: 'Teintes', teintes: ['Rouge', 'Bleu', 'Vert']),
      ];
      final lignes = LignesCarteProduit.pour(liste);
      for (final p in liste) {
        await poser(tester, p, lignes);
        expect(tester.takeException(), isNull, reason: p.nom);
      }
    });
  });
}

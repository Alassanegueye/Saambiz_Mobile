import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/features/home/presentation/filtres_boutiques.dart';
import 'package:saambiz/features/home/presentation/widgets/feuille_filtres_boutiques.dart';

/// La feuille ne doit proposer que des choix qui changent quelque chose, et
/// ne rien appliquer tant qu'on n'a pas validé.

Map<String, dynamic> boutique({
  required String nom,
  String? categorie,
  String? localisation,
  bool verifiee = false,
  num? note,
  num? nombreAvis,
}) => {
  'id': 'b-$nom',
  'nom': nom,
  if (categorie != null) 'categorie': categorie,
  if (localisation != null) 'localisation': localisation,
  'verifiee': verifiee,
  if (note != null) 'note': note,
  if (nombreAvis != null) 'nombreAvis': nombreAvis,
};

Future<FiltresBoutiques?> ouvrir(
  WidgetTester tester,
  List<Map<String, dynamic>> boutiques, {
  FiltresBoutiques filtres = const FiltresBoutiques(),
  String? cleSection,
}) async {
  FiltresBoutiques? rendu;
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              rendu = await ouvrirFiltresBoutiques(
                context,
                filtres: filtres,
                boutiques: boutiques,
                cleSection: cleSection,
                compter: (essai) =>
                    appliquerFiltresBoutiques(boutiques, essai).length,
              );
            },
            child: const Text('Ouvrir'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Ouvrir'));
  await tester.pumpAndSettle();
  return rendu;
}

void main() {
  final liste = [
    boutique(
      nom: 'Teranga Style',
      categorie: 'Mode femme',
      localisation: 'Dakar',
      verifiee: true,
      note: 4.8,
      nombreAvis: 12,
    ),
    boutique(nom: 'ABC Électro', categorie: 'Électronique', localisation: 'Thiès'),
    boutique(nom: 'Zig Déco', categorie: 'Maison', localisation: 'Dakar'),
  ];

  testWidgets('le tri d’origine porte le nom de la section', (tester) async {
    await ouvrir(tester, liste, cleSection: 'suivies');
    expect(find.text('Suivies récemment'), findsOneWidget);
    expect(find.text('Ordre conseillé'), findsNothing);
  });

  testWidgets('le bouton annonce ce que les réglages laisseraient', (
    tester,
  ) async {
    await ouvrir(tester, liste, cleSection: 'suivies');
    expect(find.text('Voir les 3 boutiques'), findsOneWidget);

    await tester.tap(find.text('Dakar'));
    await tester.pumpAndSettle();
    expect(find.text('Voir les 2 boutiques'), findsOneWidget);

    await tester.tap(find.text('Boutiques vérifiées'));
    await tester.pumpAndSettle();
    expect(find.text('Voir la boutique'), findsOneWidget);
  });

  testWidgets('fermer sans valider ne change rien', (tester) async {
    final rendu = await ouvrir(tester, liste, cleSection: 'suivies');
    await tester.tap(find.text('Mode femme'));
    await tester.pumpAndSettle();
    // Un geste vers le bas ou un appui à côté : la feuille se referme sans
    // rendre les réglages essayés.
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(rendu, isNull);
  });

  testWidgets('valider rend les réglages choisis', (tester) async {
    FiltresBoutiques? rendu;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                rendu = await ouvrirFiltresBoutiques(
                  context,
                  filtres: const FiltresBoutiques(),
                  boutiques: liste,
                  cleSection: 'suivies',
                  compter: (essai) =>
                      appliquerFiltresBoutiques(liste, essai).length,
                );
              },
              child: const Text('Ouvrir'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Ouvrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nom (A → Z)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Voir les 3 boutiques'));
    await tester.pumpAndSettle();
    expect(rendu?.tri, TriBoutiques.nomAZ);
  });

  testWidgets('une section d’une seule ville n’a pas de filtre Ville', (
    tester,
  ) async {
    final memeVille = [
      boutique(nom: 'Une', categorie: 'Maison', localisation: 'Dakar'),
      boutique(nom: 'Deux', categorie: 'Mode femme', localisation: 'Dakar'),
    ];
    await ouvrir(tester, memeVille);
    expect(find.text('Ville'), findsNothing);
    expect(find.text('Catégorie'), findsOneWidget);
  });

  testWidgets('sans badge nulle part, pas de section Confiance', (
    tester,
  ) async {
    final sansBadge = [
      boutique(nom: 'Une', categorie: 'Maison', localisation: 'Dakar'),
      boutique(nom: 'Deux', categorie: 'Mode femme', localisation: 'Thiès'),
    ];
    await ouvrir(tester, sansBadge);
    expect(find.text('Confiance'), findsNothing);
  });

  testWidgets('toutes vérifiées : le filtre ne retirerait rien', (
    tester,
  ) async {
    final toutes = [
      boutique(nom: 'Une', categorie: 'Maison', verifiee: true),
      boutique(nom: 'Deux', categorie: 'Mode femme', verifiee: true),
    ];
    await ouvrir(tester, toutes);
    expect(find.text('Confiance'), findsNothing);
  });

  testWidgets('« Réinitialiser » n’apparaît qu’une fois un réglage posé', (
    tester,
  ) async {
    await ouvrir(tester, liste, cleSection: 'suivies');
    expect(find.text('Réinitialiser'), findsNothing);

    await tester.tap(find.text('Maison'));
    await tester.pumpAndSettle();
    expect(find.text('Réinitialiser'), findsOneWidget);

    await tester.tap(find.text('Réinitialiser'));
    await tester.pumpAndSettle();
    expect(find.text('Réinitialiser'), findsNothing);
    expect(find.text('Voir les 3 boutiques'), findsOneWidget);
  });

  testWidgets('retoucher la puce choisie revient à « Toutes »', (tester) async {
    await ouvrir(tester, liste, cleSection: 'suivies');
    await tester.tap(find.text('Maison'));
    await tester.pumpAndSettle();
    expect(find.text('Voir la boutique'), findsOneWidget);

    await tester.tap(find.text('Maison'));
    await tester.pumpAndSettle();
    expect(find.text('Voir les 3 boutiques'), findsOneWidget);
  });
}

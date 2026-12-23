import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/core/widgets/champ_a_completer.dart';

/// Les messages de champ disaient le geste sans dire où : « Erreur —
/// Choisissez : contenances ». Le nom du champ ouvre maintenant la phrase,
/// et l'écran descend jusqu'à lui.
void main() {
  group('Champ', () {
    test('un choix nomme le champ avant le geste', () {
      expect(Champ.choix('Contenances'), 'Contenances : faites votre choix.');
    });

    test('une information absente se dit sans accuser', () {
      expect(
        Champ.manquant('Prix'),
        'Prix : cette information manque.',
      );
    });

    test('une valeur refusée dit ce qui ne va pas', () {
      expect(
        Champ.invalide('Fin', 'la date doit suivre celle du début'),
        'Fin : la date doit suivre celle du début.',
      );
    });

    test('la majuscule du problème retombe après les deux-points', () {
      expect(Champ.invalide('XOF', 'Saisissez le prix'), 'XOF : saisissez le prix.');
    });

    test('un point déjà écrit n’en fait pas deux', () {
      expect(Champ.invalide('Prix', 'trop élevé.'), 'Prix : trop élevé.');
    });

    test('l’astérisque des champs obligatoires ne passe pas dans la phrase', () {
      expect(Champ.manquant('Téléphone *'), 'Téléphone : cette information manque.');
      expect(Champ.choix('Catégorie :'), 'Catégorie : faites votre choix.');
    });

    test('plusieurs champs se comptent et se nomment', () {
      expect(
        Champ.plusieurs(['Catégorie', 'Prix']),
        '2 champs à compléter : Catégorie, Prix.',
      );
    });

    test('un seul champ ne se compte pas', () {
      // « 1 champ à compléter : Prix » serait une façon compliquée de dire
      // « Prix ».
      expect(Champ.plusieurs(['Prix']), 'Prix : cette information manque.');
    });

    test('un champ vide dans la liste ne compte pas', () {
      expect(Champ.plusieurs(['Prix', '  ']), 'Prix : cette information manque.');
    });

    test('aucun nom connu reste une phrase lisible', () {
      expect(Champ.plusieurs(const []), 'Il reste des champs à compléter.');
      expect(Champ.choixPlusieurs(const []), 'Il reste des choix à faire.');
    });

    test('plusieurs choix parlent de choix, pas de champs', () {
      // Un acheteur ne « complète » pas un champ : il choisit une taille.
      expect(
        Champ.choixPlusieurs(['Teintes', 'Contenances']),
        '2 choix à faire : Teintes, Contenances.',
      );
      expect(
        Champ.choixPlusieurs(['Contenances']),
        'Contenances : faites votre choix.',
      );
    });
  });

  group('MessageSousChamp', () {
    testWidgets('sans texte, rien ne s’affiche', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: MessageSousChamp(null))),
      );
      expect(find.byIcon(Icons.error_outline_rounded), findsNothing);
    });

    testWidgets('le texte s’affiche avec son icône', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: MessageSousChamp('Choisissez une valeur.')),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Choisissez une valeur.'), findsOneWidget);
      expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
    });

    testWidgets('un texte vide ne prend pas de place', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: MessageSousChamp(''))),
      );
      expect(find.byIcon(Icons.error_outline_rounded), findsNothing);
    });
  });

  group('montrerChamp', () {
    /// Un formulaire tel que l'application les pose : une liste qui garde
    /// ses champs voisins montés.
    Future<void> formulaire(
      WidgetTester tester,
      GlobalKey cle, {
      double marge = kMargeChampsFormulaire,
    }) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            cacheExtent: marge,
            children: [
              for (var i = 0; i < 20; i++) const SizedBox(height: 60),
              SizedBox(key: cle, height: 60, child: const Text('Catégorie')),
              for (var i = 0; i < 20; i++) const SizedBox(height: 60),
            ],
          ),
        ),
      ),
    );

    testWidgets('ramène à un champ sorti de l’écran', (tester) async {
      final cle = GlobalKey();
      await formulaire(tester, cle);
      expect(find.text('Catégorie'), findsNothing);

      // Pas de `await` : le défilement s'anime, et ce sont les images de
      // `pumpAndSettle` qui le font avancer.
      unawaited(montrerChamp(cle));
      await tester.pumpAndSettle();
      expect(find.text('Catégorie'), findsOneWidget);
    });

    testWidgets('sans la marge, le champ lointain reste introuvable', (
      tester,
    ) async {
      // Ce que faisaient les formulaires avant : la liste ne construit que
      // ce qui est à l'écran, et le défilement n'a rien à viser. C'est la
      // raison d'être de kMargeChampsFormulaire.
      final cle = GlobalKey();
      await formulaire(tester, cle, marge: 0);
      unawaited(montrerChamp(cle));
      await tester.pumpAndSettle();
      expect(find.text('Catégorie'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('un champ non monté ne fait rien exploser', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold()));
      await montrerChamp(null);
      await montrerChamp(GlobalKey());
      expect(tester.takeException(), isNull);
    });
  });
}

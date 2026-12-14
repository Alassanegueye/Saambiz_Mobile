/// Prix d'affichage dans d'autres devises, côté application.
///
/// Le serveur décide de ce qui est valable ; ici, on vérifie ce que l'écran
/// en fait. Deux choses comptent :
///
///  1. CE QUI SE LIT. « 12,50 € » et non « 12.5 EUR » : un prix se lit dans
///     la langue de celui qui le regarde, et un montant rond ne traîne pas
///     de décimales.
///  2. CE QUI SE JETTE. Une vieille ligne mal formée en base ne doit pas
///     faire apparaître « 0 » ou un code vide sur une fiche produit.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/core/constants/devises.dart';

void main() {
  group('Ce qui se lit', () {
    test('un montant rond ne traîne pas de décimales', () {
      const p = PrixDevise(devise: 'EUR', prix: 12, symbole: '€');
      expect(p.affichage, '12 €');
    });

    test('les centimes s’affichent quand il y en a, à la française', () {
      const p = PrixDevise(devise: 'EUR', prix: 12.5, symbole: '€');
      expect(p.affichage, '12,50 €');
    });

    test('les milliers se séparent, sans couper la ligne au mauvais endroit', () {
      const p = PrixDevise(devise: 'NGN', prix: 125000, symbole: '₦');
      // Espace insécable : « 125 000 ₦ » ne doit pas se briser en deux.
      expect(p.affichage, '125 000 ₦');
      expect(p.affichage.contains(' '), isFalse);
    });
  });

  group('Ce qui vient du serveur', () {
    test('la liste se lit avec son symbole', () {
      final liste = lirePrixDevises([
        {'devise': 'EUR', 'prix': 4.5, 'symbole': '€'},
        {'devise': 'USD', 'prix': 5, 'symbole': '\$'},
      ]);

      expect(liste, hasLength(2));
      expect(liste.first.devise, 'EUR');
      expect(liste.first.affichage, '4,50 €');
      expect(liste.last.affichage, '5 \$');
    });

    test('un symbole absent se retrouve dans la table locale', () {
      final liste = lirePrixDevises([
        {'devise': 'eur', 'prix': '4.5'},
      ]);

      expect(liste.single.devise, 'EUR');
      expect(liste.single.symbole, '€');
    });

    test('une devise que l’application ne connaît pas s’affiche par son code', () {
      final liste = lirePrixDevises([
        {'devise': 'ZZZ', 'prix': 7},
      ]);

      expect(liste.single.symbole, 'ZZZ');
      expect(liste.single.valide, isFalse, reason: 'code hors de la table');
    });

    test('ce qui ne s’afficherait pas proprement est écarté', () {
      final liste = lirePrixDevises([
        {'devise': 'EUR', 'prix': 4.5},
        {'devise': 'USD', 'prix': 0},
        {'devise': '', 'prix': 9},
        'pas un objet',
      ]);

      expect(liste.map((p) => p.devise), ['EUR']);
    });

    test('rien à afficher quand le produit n’a que son prix en francs', () {
      expect(lirePrixDevises(null), isEmpty);
      expect(lirePrixDevises(const []), isEmpty);
    });
  });

  group('Ce qui repart au serveur', () {
    test('le code et le montant, sans le symbole qui vient de lui', () {
      const p = PrixDevise(devise: 'EUR', prix: 4.5, symbole: '€');
      expect(p.versJson(), {'devise': 'EUR', 'prix': 4.5});
    });
  });

  test('le franc CFA n’est pas proposé : c’est déjà le champ « Prix »', () {
    expect(kDevises.containsKey('XOF'), isFalse);
    expect(kDevises['EUR']?.symbole, '€');
  });
}

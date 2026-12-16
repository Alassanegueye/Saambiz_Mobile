/// Les avis, tels que l'application les lit.
///
/// Une seule forme sert la boutique et le produit, parce que c'est la même
/// chose qu'on lit. Ce que les deux ne partagent pas, c'est leur compte : le
/// serveur les tient séparés (voir `avis.service.js`), et l'application n'a
/// donc jamais à les additionner elle-même.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/features/avis/data/avis_remote_datasource.dart';

void main() {
  group('Un avis', () {
    test('compose le nom de l\'auteur depuis le compte joint', () {
      final avis = Avis.fromJson({
        'id': 'a1',
        'note': 5,
        'commentaire': 'Très beau boubou',
        'acheteur': {'prenom': 'Fatou', 'nom': 'Ndiaye'},
        'createdAt': '2026-12-10T10:00:00.000Z',
      });
      expect(avis.auteur, 'Fatou Ndiaye');
      expect(avis.note, 5);
      expect(avis.date, isNotNull);
    });

    test('nomme « Client SaamBiz » quand le compte est parti', () {
      // Le compte supprimé n'emporte pas l'avis : il reste lisible, sans nom.
      final avis = Avis.fromJson({'id': 'a1', 'note': 4});
      expect(avis.auteur, 'Client SaamBiz');
      expect(avis.photoAuteur, isNull);
    });

    test('porte le badge « achat vérifié » quand le serveur le donne', () {
      expect(
        Avis.fromJson({
          'id': 'a',
          'note': 5,
          'achatVerifie': true,
        }).achatVerifie,
        isTrue,
      );
      // Absent = non vérifié, jamais « vrai par défaut » : le badge dit que
      // la marchandise a été reçue, et il ne doit pas le dire à tort.
      expect(Avis.fromJson({'id': 'b', 'note': 5}).achatVerifie, isFalse);
    });
  });

  group('Une liste d\'avis', () {
    test('lit la moyenne, le total et la répartition', () {
      final liste = ListeAvis.fromJson({
        'moyenne': 4.3,
        'total': 3,
        'repartition': {'5': 2, '4': 0, '3': 1, '2': 0, '1': 0},
        'avis': [
          {'id': 'a1', 'note': 5},
          {'id': 'a2', 'note': 5},
          {'id': 'a3', 'note': 3},
        ],
      });
      expect(liste.moyenne, 4.3);
      expect(liste.total, 3);
      expect(liste.avis, hasLength(3));
      // La moyenne seule cache la forme de l'opinion : deux « 5 » et un « 3 »
      // ne se lisent pas comme trois « 4 ».
      expect(liste.repartition[5], 2);
      expect(liste.repartition[3], 1);
      expect(liste.repartition[4], 0);
    });

    test('une boutique sans répartition reste lisible', () {
      // Les avis de boutique n'en portent pas : l'écran n'affiche alors
      // simplement pas les barres.
      final liste = ListeAvis.fromJson({
        'moyenne': 5,
        'total': 1,
        'avis': [
          {'id': 'a1', 'note': 5},
        ],
      });
      expect(liste.repartition, isEmpty);
      expect(liste.total, 1);
    });

    test('un produit sans avis rend zéro, pas une erreur', () {
      final liste = ListeAvis.fromJson({'moyenne': 0, 'total': 0, 'avis': []});
      expect(liste.moyenne, 0);
      expect(liste.total, 0);
      expect(liste.avis, isEmpty);
    });

    test('ignore une entrée illisible au lieu de tout perdre', () {
      final liste = ListeAvis.fromJson({
        'moyenne': 4,
        'total': 2,
        'avis': [
          {'id': 'a1', 'note': 4},
          'pas un avis',
        ],
      });
      expect(liste.avis, hasLength(1));
    });

    test('la liste vide est une constante utilisable à l\'ouverture', () {
      expect(ListeAvis.vide.total, 0);
      expect(ListeAvis.vide.avis, isEmpty);
    });
  });
}

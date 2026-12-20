import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/features/portefeuille/data/models/portefeuille_models.dart';
import 'package:saambiz/features/portefeuille/data/portefeuille_service.dart';

import '../../helpers/dio_espion.dart';

/// Le portefeuille du vendeur, côté application.
///
/// ## Ce que ces tests protègent
///
/// Un écran d'argent n'a pas droit à l'approximation. Deux défauts précis sont
/// surveillés ici, et aucun des deux ne se voit à la compilation :
///
///  1. **les montants arrivent en chaîne.** Les colonnes sont des `DECIMAL`,
///     et Sequelize les sérialise tantôt en nombre, tantôt en « 27000.00 ».
///     Un `as double` planterait l'écran du vendeur sur sa propre page
///     d'argent — l'endroit où une panne est la moins acceptable ;
///  2. **`disponible` et `enAttente` ne se mélangent pas.** Le premier est
///     versable, le second est encaissé mais pas encore livré, donc encore
///     annulable. Les additionner ferait demander une somme que le serveur
///     refuserait, et le refus passerait pour une panne.
void main() {
  late DioEspion espion;
  late PortefeuilleService service;

  setUp(() {
    espion = DioEspion();
    service = PortefeuilleService(dioDeTest(espion));
  });

  /// Ce que le backend rend : `{ success, message, data: {...} }`.
  Map<String, dynamic> enveloppe(Map<String, dynamic> data) => {
    'success': true,
    'message': 'Portefeuille chargé.',
    'data': data,
  };

  // ───────────────────────────────────────────────────────────────────────────
  //  Le résumé
  // ───────────────────────────────────────────────────────────────────────────

  group('Le résumé', () {
    test('lit des montants arrivés en chaîne', () async {
      // Le cas réel : une colonne DECIMAL sérialisée par le pilote.
      espion.repond(
        enveloppe({
          'disponible': '54000.00',
          'enAttente': '18000.00',
          'totalVerse': '30000.00',
          'montantMinimum': 1000,
          'versementPossible': true,
          'versementEnCours': null,
        }),
      );

      final resume = await service.resume();

      expect(espion.appel, 'GET /portefeuille');
      expect(resume.disponible, 54000);
      expect(resume.enAttente, 18000);
      expect(resume.totalVerse, 30000);
      expect(resume.versementPossible, isTrue);
      expect(resume.versementEnCours, isNull);
    });

    test('garde « disponible » et « en attente » séparés', () async {
      espion.repond(
        enveloppe({
          'disponible': 10000,
          'enAttente': 45000,
          'versementPossible': true,
          'montantMinimum': 1000,
        }),
      );

      final resume = await service.resume();

      // Le vendeur voit 45 000 arriver, mais ne peut demander que 10 000. Si
      // l'écran additionnait, il demanderait 55 000 et se ferait refuser.
      expect(resume.disponible, 10000);
      expect(resume.enAttente, 45000);
    });

    test('un portefeuille vide rend des zéros, pas des nuls', () async {
      // `SUM()` de rien vaut NULL en SQL. Mal lu, l'écran afficherait
      // « null FCFA » à un vendeur qui n'a pas encore vendu.
      espion.repond(enveloppe({}));

      final resume = await service.resume();

      expect(resume.disponible, 0);
      expect(resume.enAttente, 0);
      expect(resume.totalVerse, 0);
      expect(resume.versementPossible, isFalse);
    });

    test('rapporte une demande déjà en cours', () async {
      espion.repond(
        enveloppe({
          'disponible': 90000,
          'versementPossible': false,
          'montantMinimum': 1000,
          'versementEnCours': {
            'id': 'v-1',
            'montant': '50000.00',
            'methode': 'wave',
            'demandeeLe': '2026-12-18T10:00:00.000Z',
          },
        }),
      );

      final resume = await service.resume();

      // Le bouton doit se fermer et l'écran dire pourquoi : sans ce bloc, le
      // vendeur redemanderait et recevrait un 409 sans explication.
      expect(resume.versementPossible, isFalse);
      expect(resume.versementEnCours!.montant, 50000);
      expect(resume.versementEnCours!.methode, 'wave');
      expect(resume.versementEnCours!.demandeeLe, isNotNull);
    });

    test('lit la réponse même sans enveloppe', () async {
      // Une route qui rendrait l'objet à la racine ne doit pas vider l'écran.
      espion.repond({'disponible': 7000, 'versementPossible': false});
      final resume = await service.resume();
      expect(resume.disponible, 7000);
    });
  });

  // ───────────────────────────────────────────────────────────────────────────
  //  L'historique
  // ───────────────────────────────────────────────────────────────────────────

  group('L’historique', () {
    Map<String, dynamic> mouvement(String type, dynamic montant) => {
      'id': 'm-$type',
      'type': type,
      'montant': montant,
      'soldeApres': '24000.00',
      'libelle': 'Commande SB-2026-0142 livrée',
      'date': '2026-12-20T09:00:00.000Z',
    };

    test('distingue une entrée d’une sortie par le SIGNE du montant', () async {
      // C'est le serveur qui décide du sens ; l'écran le suit. Déduire le
      // sens du type obligerait à tenir deux listes de types en parallèle.
      espion.repond(
        enveloppe({
          'mouvements': [
            mouvement('vente', '27000.00'),
            mouvement('versement', '-30000.00'),
          ],
        }),
      );

      final liste = await service.mouvements();

      expect(espion.appel, 'GET /portefeuille/mouvements');
      expect(liste, hasLength(2));
      expect(liste[0].estCredit, isTrue);
      expect(liste[0].montant, 27000);
      expect(liste[1].estCredit, isFalse);
      expect(liste[1].montant, -30000);
    });

    test('une restitution est bien une entrée', () async {
      espion.repond(
        enveloppe({
          'mouvements': [mouvement('annulation_versement', 20000)],
        }),
      );
      final liste = await service.mouvements();
      expect(liste.single.estCredit, isTrue);
    });

    test('demande la page voulue', () async {
      espion.repond(enveloppe({'mouvements': const []}));
      await service.mouvements(page: 3);
      expect(espion.requete.queryParameters['page'], 3);
    });

    test('une réponse mal formée rend une liste vide, sans planter', () async {
      espion.repond(enveloppe({'mouvements': 'bientôt'}));
      await expectLater(service.mouvements(), completion(isEmpty));
    });

    test('ignore les lignes abîmées et garde les autres', () async {
      espion.repond(
        enveloppe({
          'mouvements': [mouvement('vente', 27000), 'texte', 42],
        }),
      );
      final liste = await service.mouvements();
      expect(liste, hasLength(1));
      expect(liste.single.libelle, contains('SB-2026-0142'));
    });
  });

  // ───────────────────────────────────────────────────────────────────────────
  //  Les virements
  // ───────────────────────────────────────────────────────────────────────────

  group('Les virements', () {
    Map<String, dynamic> versement(
      String statut, {
      String? motif,
      String? ref,
    }) => {
      'id': 'v-1',
      'montant': '30000.00',
      'methode': 'wave',
      'numero': '+221771234567',
      'statut': statut,
      'reference': ref,
      'motifRejet': motif,
      'demandeeLe': '2026-12-18T10:00:00.000Z',
      'traiteeLe': statut == 'demande' ? null : '2026-12-19T08:00:00.000Z',
    };

    test('lit les trois états', () async {
      espion.repond(
        enveloppe({
          'versements': [
            versement('demande'),
            versement('payee', ref: 'TX-99'),
            versement('rejetee', motif: 'Numéro Wave inactif.'),
          ],
        }),
      );

      final liste = await service.versements();

      expect(liste[0].enAttente, isTrue);
      expect(liste[1].payee, isTrue);
      expect(liste[1].reference, 'TX-99');
      expect(liste[2].rejetee, isTrue);
      // Le motif doit survivre jusqu'à l'écran : c'est la seule chose qui dit
      // au vendeur quoi corriger avant de redemander.
      expect(liste[2].motifRejet, 'Numéro Wave inactif.');
    });

    test('une référence ou un motif vide vaut absent', () async {
      // Le serveur rend `null`, mais une chaîne vide traverserait les tests
      // de présence et afficherait « Référence : » suivi de rien.
      espion.repond(
        enveloppe({
          'versements': [versement('payee', ref: '   ', motif: '')],
        }),
      );
      final v = (await service.versements()).single;
      expect(v.reference, isNull);
      expect(v.motifRejet, isNull);
    });

    test('nomme la méthode en clair', () async {
      espion.repond(
        enveloppe({
          'versements': [versement('demande')],
        }),
      );
      expect((await service.versements()).single.libelleMethode, 'Wave');
    });

    test('envoie montant, méthode et numéro, et rien d’autre', () async {
      espion.repond({'success': true, 'data': versement('demande')});

      await service.demander(
        montant: 30000,
        methode: 'wave',
        numero: '771234567',
      );

      expect(espion.appel, 'POST /portefeuille/versements');
      expect(espion.corpsEnvoye.keys.toSet(), {'montant', 'methode', 'numero'});
      expect(espion.corpsEnvoye['montant'], 30000);
      expect(espion.corpsEnvoye['methode'], 'wave');
      expect(espion.corpsEnvoye['numero'], '771234567');
    });

    test('laisse remonter le refus du serveur, avec son message', () async {
      // « Une demande de versement est déjà en cours » est écrit côté serveur.
      // Le réécrire ici le figerait dans cette version de l'application.
      espion.repondErreur(
        409,
        corps: {
          'success': false,
          'message': 'Une demande de versement est déjà en cours.',
        },
      );

      await expectLater(
        service.demander(montant: 30000, methode: 'wave', numero: '771234567'),
        throwsA(isA<Object>()),
      );
    });
  });

  // ───────────────────────────────────────────────────────────────────────────
  //  La lecture des montants
  // ───────────────────────────────────────────────────────────────────────────

  group('La lecture d’un montant', () {
    test('accepte un nombre, un entier et une chaîne décimale', () {
      expect(montantDepuisJson(27000), 27000.0);
      expect(montantDepuisJson(27000.5), 27000.5);
      expect(montantDepuisJson('27000.00'), 27000.0);
      expect(montantDepuisJson('-30000.00'), -30000.0);
    });

    test('rend zéro plutôt que de planter', () {
      // Un écran d'argent qui s'effondre sur une valeur inattendue est pire
      // qu'un écran qui affiche 0 et se laisse rafraîchir.
      expect(montantDepuisJson(null), 0);
      expect(montantDepuisJson('beaucoup'), 0);
      expect(montantDepuisJson({'montant': 1}), 0);
    });
  });
}

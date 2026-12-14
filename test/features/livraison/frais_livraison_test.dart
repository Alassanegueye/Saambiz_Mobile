import 'package:dartz/dartz.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/core/errors/failure.dart';
import 'package:saambiz/features/livraison/data/datasources/frais_livraison_remote_datasource.dart';
import 'package:saambiz/features/livraison/data/models/frais_livraison_model.dart';
import 'package:saambiz/features/livraison/data/repositories/frais_livraison_repository.dart';
import 'package:saambiz/features/livraison/presentation/bloc/frais_livraison_bloc.dart';
import 'package:saambiz/features/livraison/presentation/bloc/frais_livraison_event.dart';
import 'package:saambiz/features/livraison/presentation/bloc/frais_livraison_state.dart';
import 'package:saambiz/features/livraison/presentation/pages/frais_livraison_page.dart';
import 'package:saambiz/injection_container.dart';

/// LES FRAIS DE LIVRAISON DU VENDEUR — un tarif, un seul, et jamais deux
/// boutons pour le même état.
///
/// Chaque vendeur fixe ce qu'il facture pour livrer ; l'ancien montant de
/// 1 000 FCFA, le même pour tout le pays, a disparu du serveur. L'écran doit
/// montrer l'un OU l'autre : « Ajouter » tant qu'il n'y a pas de tarif, le
/// montant et « Modifier » dès qu'il y en a un. Les deux en même temps
/// laisserait croire qu'on peut en avoir plusieurs, ce que la base refuse.
///
/// Est également retenu ici que les phrases affichées après un appel —
/// succès comme refus — sont celles du serveur, relayées telles quelles.

/// Un serveur en mémoire : il tient la même règle d'unicité que le vrai.
class _FauxDatasource implements FraisLivraisonRemoteDataSource {
  int? montant;

  /// Montants reçus, dans l'ordre : dit ce qui est réellement parti.
  final envoyes = <int>[];

  _FauxDatasource({this.montant});

  @override
  Future<EtatFraisLivraison> mesFrais() async => montant == null
      ? const EtatFraisLivraison(
          message:
              "Vous n'avez pas encore fixé vos frais de livraison. "
              'En attendant, vos commandes n\'en portent aucun : la livraison '
              'reste à convenir avec le client.',
        )
      : EtatFraisLivraison(
          frais: FraisLivraisonModel(id: 'f1', montant: montant!),
          message: null,
        );

  @override
  Future<EtatFraisLivraison> creer(int montant) async {
    envoyes.add(montant);
    if (this.montant != null) {
      // Ce que le vrai serveur renvoie en 409, message compris.
      throw DioException(
        requestOptions: RequestOptions(path: '/frais-livraison'),
        response: Response(
          requestOptions: RequestOptions(path: '/frais-livraison'),
          statusCode: 409,
          data: {
            'success': false,
            'message': 'Vous avez déjà des frais de livraison. '
                'Modifiez-les plutôt que d\'en ajouter d\'autres.',
          },
        ),
      );
    }
    this.montant = montant;
    return EtatFraisLivraison(
      frais: FraisLivraisonModel(id: 'f1', montant: montant),
      message: 'Vos frais de livraison sont enregistrés.',
    );
  }

  @override
  Future<EtatFraisLivraison> modifier(int montant) async {
    envoyes.add(montant);
    this.montant = montant;
    return EtatFraisLivraison(
      frais: FraisLivraisonModel(id: 'f1', montant: montant),
      message: 'Vos frais de livraison ont été modifiés.',
    );
  }
}

void main() {
  late _FauxDatasource serveur;

  Future<void> brancher({int? montant}) async {
    await sl.reset();
    serveur = _FauxDatasource(montant: montant);
    sl.registerFactory<FraisLivraisonBloc>(
      () => FraisLivraisonBloc(FraisLivraisonRepository(serveur)),
    );
  }

  Future<void> ouvrir(WidgetTester tester) async {
    // Un écran de téléphone : la page tient en entier, boutons compris.
    tester.view.physicalSize = const Size(1170, 2532);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: FraisLivraisonPage()));
    await tester.pumpAndSettle();
  }

  group("Tant qu'aucun tarif n'est enregistré", () {
    testWidgets('l\'écran propose « Ajouter », et rien à modifier', (
      tester,
    ) async {
      await brancher();
      await ouvrir(tester);

      expect(find.text('Ajouter'), findsOneWidget);
      expect(find.text('Modifier'), findsNothing);
    });

    testWidgets('l\'explication affichée est celle du serveur', (tester) async {
      // L'application n'écrit pas ce qu'il advient d'une commande sans
      // tarif : le serveur seul le sait, et se corrige sans mise à jour.
      await brancher();
      await ouvrir(tester);

      expect(find.textContaining('à convenir avec le client'), findsOneWidget);
    });
  });

  group('Dès qu\'un tarif existe', () {
    testWidgets('« Ajouter » disparaît, le montant et « Modifier » restent', (
      tester,
    ) async {
      await brancher(montant: 2500);
      await ouvrir(tester);

      expect(find.text('Ajouter'), findsNothing);
      expect(find.text('Modifier'), findsOneWidget);
      expect(find.textContaining('2'), findsWidgets);
      expect(
        find.textContaining('500 FCFA'),
        findsOneWidget,
        reason: 'le montant enregistré doit se lire sur la page',
      );
    });

    testWidgets('un tarif à zéro se lit « Livraison offerte », pas « 0 FCFA »', (
      tester,
    ) async {
      // Zéro enregistré est un choix du vendeur ; l'absence de tarif est
      // autre chose. Les deux ne doivent pas se ressembler à l'écran.
      await brancher(montant: 0);
      await ouvrir(tester);

      expect(find.text('Livraison offerte'), findsOneWidget);
      expect(find.text('Ajouter'), findsNothing);
      expect(find.text('Modifier'), findsOneWidget);
    });
  });

  group('Le bloc', () {
    test('la lecture sans tarif garde le message du serveur, sans succès', () async {
      await brancher();
      final bloc = sl<FraisLivraisonBloc>()..add(ChargerFraisLivraison());
      await bloc.stream.firstWhere((e) => e is! FraisLivraisonChargement);

      final etat = bloc.state as FraisLivraisonCharges;
      expect(etat.defini, isFalse);
      expect(etat.succes, isNull, reason: 'une lecture n\'annonce rien');
      expect(etat.etat.message, contains('à convenir'));
      await bloc.close();
    });

    test('la création relaie la phrase du serveur, pas une phrase à nous', () async {
      await brancher();
      final bloc = sl<FraisLivraisonBloc>()..add(CreerFraisLivraison(1500));
      await bloc.stream.firstWhere((e) => e is! FraisLivraisonChargement);

      final etat = bloc.state as FraisLivraisonCharges;
      expect(etat.montant, 1500);
      expect(etat.succes, 'Vos frais de livraison sont enregistrés.');
      expect(serveur.envoyes, [1500]);
      await bloc.close();
    });

    test('un second tarif est refusé, et le refus s\'affiche tel que le serveur l\'écrit', () async {
      await brancher(montant: 1500);
      final bloc = sl<FraisLivraisonBloc>()..add(CreerFraisLivraison(3000));
      await bloc.stream.firstWhere((e) => e is! FraisLivraisonChargement);

      final etat = bloc.state;
      expect(etat, isA<FraisLivraisonErreur>());
      expect(
        (etat as FraisLivraisonErreur).message,
        contains('Modifiez-les'),
        reason: 'le 409 générique de Dio ne doit pas remplacer le message',
      );
      await bloc.close();
    });

    test('modifier ne crée jamais un second tarif', () async {
      await brancher(montant: 1500);
      final bloc = sl<FraisLivraisonBloc>()..add(ModifierFraisLivraison(2500));
      await bloc.stream.firstWhere((e) => e is! FraisLivraisonChargement);

      final etat = bloc.state as FraisLivraisonCharges;
      expect(etat.montant, 2500);
      expect(etat.succes, 'Vos frais de livraison ont été modifiés.');
      await bloc.close();
    });
  });

  group('Le montant lu du serveur', () {
    test('accepte un DECIMAL sérialisé en chaîne', () {
      final etat = EtatFraisLivraison.fromJson({
        'fraisLivraison': {'id': 'f1', 'montant': '1500.00'},
      });
      expect(etat.frais!.montant, 1500);
    });

    test('distingue « pas de tarif » d\'un tarif à zéro', () {
      final absent = EtatFraisLivraison.fromJson({'fraisLivraison': null});
      final offerte = EtatFraisLivraison.fromJson({
        'fraisLivraison': {'id': 'f1', 'montant': 0},
      });
      expect(absent.defini, isFalse);
      expect(offerte.defini, isTrue);
      expect(offerte.frais!.montant, 0);
    });
  });
}

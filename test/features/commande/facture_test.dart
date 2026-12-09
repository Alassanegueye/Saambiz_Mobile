import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/features/commande/data/models/facture_model.dart';
import 'package:saambiz/features/commande/presentation/widgets/bouton_facture.dart';
import 'package:saambiz/features/commande/data/models/commande_model.dart';
import 'package:saambiz/features/commande/presentation/widgets/commande_card.dart';

/// La facture dans l'application.
///
/// Deux choses à tenir, et une seule est visible :
///
///  1. **Le bouton n'apparaît que s'il y a une pièce à montrer.** Une commande
///     non payée n'a pas de facture ; proposer de l'ouvrir ferait promettre un
///     document qui n'existe pas, et le serveur répondrait 404.
///  2. **Le lien n'est jamais gardé.** Le serveur signe une adresse valable
///     dix minutes ; la conserver dans l'état de la commande donnerait un lien
///     périmé avant le premier appui. Le modèle accepte donc `url` nul, et
///     l'écran doit le dire au lieu d'ouvrir du vide.

CommandeModel _commande({
  String statut = 'livree',
  String statutPaiement = 'paye',
}) => CommandeModel(
  id: 'c1',
  referenceCommande: 'CMD-2026-N9WEBH',
  acheteurId: 'a1',
  vendeurId: 'v1',
  montantProduits: 9000,
  fraisLivraison: 0,
  montantTotal: 9000,
  statut: statut,
  statutPaiement: statutPaiement,
  modeLivraison: 'livraison',
  modePaiement: 'a_la_livraison',
  adresseLivraison: 'Dakar, Sénégal',
  numeroTelephone: null,
  note: null,
  createdAt: DateTime(2026, 11, 12),
  lignes: const [],
  vendeurNom: 'Alassane GUEYE',
  boutiqueNom: 'FootShop',
);

Future<void> _afficher(WidgetTester tester, CommandeModel commande) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: CommandeCard(commande: commande, onTap: () {}),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('Le modèle de facture', () {
    test('lit la réponse du serveur', () {
      final f = FactureModel.fromJson(const {
        'numero': 'FAC-CHEZ-AWA-2026-0042',
        'type': 'facture',
        'emiseLe': '2026-12-09T14:32:00.000Z',
        'montantTotal': 54000,
        'devise': 'XOF',
        'url': 'https://exemple.r2.dev/signe',
        'expireDansSecondes': 600,
      });
      expect(f.numero, 'FAC-CHEZ-AWA-2026-0042');
      expect(f.estFacture, isTrue);
      expect(f.libelle, 'Facture');
      expect(f.emiseLe, DateTime.utc(2026, 12, 9, 14, 32));
      expect(f.montantTotal, 54000);
      expect(f.url, isNotNull);
    });

    test('dit « Reçu » quand la boutique n\'a pas de NINEA', () {
      // Le serveur n'intitule « facture » que ce qui en est une. L'application
      // ne doit pas réécrire ce mot sur un document qui dit autre chose.
      final f = FactureModel.fromJson(const {
        'numero': 'REC-CHEZ-AWA-2026-0042',
        'type': 'recu',
        'montantTotal': '9000',
      });
      expect(f.estFacture, isFalse);
      expect(f.libelle, 'Reçu');
      expect(f.montantTotal, 9000);
    });

    test('accepte une pièce dont le fichier n\'est pas encore écrit', () {
      // Le PDF est rendu APRÈS le commit du paiement : entre les deux, la
      // facture existe sans fichier. Un modèle qui exigerait `url` ferait
      // planter l'écran exactement pendant cette fenêtre.
      final f = FactureModel.fromJson(const {
        'numero': 'REC-X-2026-0001',
        'type': 'recu',
        'montantTotal': 0,
        'url': null,
      });
      expect(f.url, isNull);
      expect(f.expireDansSecondes, isNull);
    });

    test('traite une adresse vide comme une absence d\'adresse', () {
      final f = FactureModel.fromJson(const {
        'numero': 'REC-X-2026-0002',
        'type': 'recu',
        'montantTotal': 0,
        'url': '   ',
      });
      expect(f.url, isNull);
    });
  });

  group('Le bouton sur la carte de commande', () {
    testWidgets('apparaît dès que la commande est payée', (tester) async {
      await _afficher(tester, _commande());
      expect(find.byType(BoutonFacture), findsOneWidget);
      expect(find.text('Facture'), findsOneWidget);
    });

    testWidgets('reste absent tant que rien n\'est payé', (tester) async {
      await _afficher(tester, _commande(statutPaiement: 'non_paye'));
      expect(find.byType(BoutonFacture), findsNothing);
    });

    testWidgets('disparaît sur une commande annulée', (tester) async {
      // Un paiement encaissé puis annulé est remboursé : il n'y a pas de vente
      // à facturer, et le serveur n'émet rien. Le bouton ne doit pas promettre
      // un document que personne n'a produit.
      await _afficher(tester, _commande(statut: 'annulee'));
      expect(find.byType(BoutonFacture), findsNothing);
    });
  });
}

import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/core/services/comptes_memorises.dart';
import 'package:saambiz/core/services/migration_stockage.dart';
import 'package:saambiz/core/services/portee_compte.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Ce qu'un téléphone porte APRÈS la version 1.0.0+12, avant mise à jour :
/// une session ouverte, trois comptes mémorisés avec leurs jetons, un panier
/// et des favoris sous les anciennes clés **globales**.
Map<String, Object> _ancienTelephone() => {
  'jwt_token': 'jeton-acces-abc',
  'refresh_token': 'jeton-refresh-xyz',
  'user_id': '42',
  'comptes_memorises': jsonEncode([
    {
      'id': '42',
      'prenom': 'Aïssatou',
      'nom': 'Diop',
      'email': 'aissatou@exemple.sn',
      'telephone': '771234567',
      'role': 'Vendeur',
      'refreshToken': 'refresh-42',
      'derniereUtilisation': '2026-11-20T10:00:00.000',
      'boutique': 'Chez Aïssatou',
    },
    {
      'id': '7',
      'prenom': 'Mamadou',
      'nom': 'Fall',
      'email': 'mamadou@exemple.sn',
      'telephone': '770000000',
      'role': 'Acheteur',
      'refreshToken': 'refresh-7',
      'derniereUtilisation': '2026-11-18T10:00:00.000',
    },
    {
      'id': '9',
      'prenom': 'Fatou',
      'nom': 'Sow',
      'email': 'fatou@exemple.sn',
      'telephone': '775555555',
      'role': 'Acheteur',
      'refreshToken': null,
      'derniereUtilisation': '2026-11-10T10:00:00.000',
    },
  ]),
};

const String _ancienPanier =
    '[{"produitId":"p1","nom":"Thiéboudienne","prix":2500,"image":"",'
    '"vendeurId":"v1","vendeurNom":"Chez Aïssatou","quantite":3}]';

const String _anciensFavoris =
    '[{"id":"p9","nom":"Boubou brodé","prix":15000,"image":"",'
    '"vendeurId":"v1","disponible":true,"enRupture":false}]';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SharedPreferences prefs;
  late FlutterSecureStorage stockage;

  /// Prépare un téléphone qui vient d'être mis à jour.
  Future<void> telephoneMisAJour({
    Map<String, Object>? securise,
    Map<String, Object> locales = const {},
  }) async {
    FlutterSecureStorage.setMockInitialValues(
      Map<String, String>.from(securise ?? _ancienTelephone()),
    );
    SharedPreferences.setMockInitialValues(locales);
    prefs = await SharedPreferences.getInstance();
    stockage = const FlutterSecureStorage();
    PorteeCompte.changements.value = 0;
  }

  Future<void> migrer() =>
      MigrationStockage(prefs: prefs, stockage: stockage).executer();

  group('Mise à jour de l’application : aucune perte de donnée métier', () {
    test('la session reste ouverte, les jetons sont intacts', () async {
      await telephoneMisAJour();
      await migrer();

      expect(await stockage.read(key: 'jwt_token'), 'jeton-acces-abc');
      expect(await stockage.read(key: 'refresh_token'), 'jeton-refresh-xyz');
      expect(await stockage.read(key: 'user_id'), '42');
    });

    test(
      'les trois comptes mémorisés sont là, avec leurs jetons et leur boutique',
      () async {
        await telephoneMisAJour();
        await migrer();

        final comptes = await ComptesMemorises(stockage: stockage).lister();
        expect(comptes.map((c) => c.id), ['42', '7', '9']);
        expect(comptes[0].boutique, 'Chez Aïssatou');
        expect(comptes[0].refreshToken, 'refresh-42');
        expect(comptes[0].sessionOuverte, isTrue);
        expect(comptes[1].refreshToken, 'refresh-7');
        // Compte déconnecté avant la mise à jour : il reste proposé, sans
        // session — exactement comme avant.
        expect(comptes[2].sessionOuverte, isFalse);
      },
    );

    test(
      'le panier et les favoris sont repris sous le compte connecté',
      () async {
        await telephoneMisAJour(
          locales: {
            'panier_items': _ancienPanier,
            'saambiz.favoris.produits': _anciensFavoris,
          },
        );
        await migrer();

        expect(prefs.getString('panier_items.42'), _ancienPanier);
        expect(prefs.getString('saambiz.favoris.produits.42'), _anciensFavoris);
        // L'ancienne clé globale ne doit plus rien montrer au compte suivant.
        expect(prefs.getString('panier_items'), isNull);
        expect(prefs.getString('saambiz.favoris.produits'), isNull);
        expect(PorteeCompte.lire(prefs), '42');
      },
    );

    test(
      'personne de connecté : le panier revient à la portée « invité »',
      () async {
        await telephoneMisAJour(
          securise: {},
          locales: {'panier_items': _ancienPanier},
        );
        await migrer();

        expect(prefs.getString('panier_items.invite'), _ancienPanier);
        expect(prefs.getString('panier_items'), isNull);
        expect(PorteeCompte.lire(prefs), PorteeCompte.invite);
      },
    );

    test('un téléphone sans rien à reprendre traverse sans bruit', () async {
      await telephoneMisAJour(securise: {});
      await migrer();

      expect(prefs.getInt(MigrationStockage.cleVersion), 1);
      expect(prefs.getString('panier_items.invite'), isNull);
    });
  });

  group('La migration ne se rejoue pas et supporte d’être rejouée', () {
    test('une seconde exécution ne touche plus aux clés locales', () async {
      await telephoneMisAJour(locales: {'panier_items': _ancienPanier});
      await migrer();

      // Le compte remplit son panier après la migration.
      await prefs.setString('panier_items.42', '[]');
      await migrer();

      expect(prefs.getString('panier_items.42'), '[]');
    });

    test(
      'rejouée après une interruption, elle n’écrase pas la copie cloisonnée',
      () async {
        // Migration interrompue : la copie cloisonnée existe déjà, et la
        // clé globale n'a pas encore été retirée.
        await telephoneMisAJour(
          locales: {
            'panier_items': _ancienPanier,
            'panier_items.42': '[]',
            PorteeCompte.cle: '42',
          },
        );
        await migrer();

        expect(prefs.getString('panier_items.42'), '[]');
        expect(prefs.getString('panier_items'), isNull);
      },
    );

    test('le marqueur de version est posé une fois la reprise faite', () async {
      await telephoneMisAJour();
      expect(prefs.getInt(MigrationStockage.cleVersion), isNull);
      await migrer();
      expect(
        prefs.getInt(MigrationStockage.cleVersion),
        MigrationStockage.versionCourante,
      );
    });
  });

  group('Re-scellement du stockage sécurisé', () {
    test('chaque clé existante est réécrite à l’identique', () async {
      await telephoneMisAJour();
      await migrer();

      // Le re-scellement passe par une écriture : c'est elle qui réapplique
      // l'accessibilité du trousseau (first_unlock_this_device). La valeur,
      // elle, ne doit pas bouger d'un caractère.
      final apres = await stockage.readAll();
      for (final cle in MigrationStockage.clesSecurisees) {
        expect(apres[cle], _ancienTelephone()[cle], reason: cle);
      }
    });

    test('une clé absente n’est pas créée', () async {
      await telephoneMisAJour(securise: {'jwt_token': 'a'});
      await migrer();

      expect(await stockage.read(key: 'refresh_token'), isNull);
      expect(await stockage.read(key: 'comptes_memorises'), isNull);
    });
  });
}

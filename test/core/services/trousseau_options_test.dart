import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Les options du coffre ne vivent qu'à un seul endroit du code, et aucun
/// test d'interface ne les traverse : une mauvaise valeur ne casse rien
/// visiblement, elle rend seulement les jetons lisibles depuis une
/// sauvegarde. D'où cette lecture de fichier.
void main() {
  late String injection;

  setUpAll(() {
    injection = File('lib/injection_container.dart').readAsStringSync();
  });

  test(
    'le trousseau iOS est « ThisDeviceOnly » : les jetons ne partent pas '
    'dans une sauvegarde',
    () {
      // `first_unlock` sans `ThisDeviceOnly` = kSecAttrAccessibleAfterFirstUnlock :
      // l'élément est inclus dans les sauvegardes iTunes/iCloud chiffrées et
      // se restaure sur un AUTRE iPhone. Avec `comptes_memorises`, c'est
      // jusqu'à cinq sessions reprises par qui tient la sauvegarde.
      expect(
        injection,
        contains('KeychainAccessibility.first_unlock_this_device'),
      );
      expect(
        RegExp(r'KeychainAccessibility\.first_unlock\b').hasMatch(injection),
        isFalse,
        reason: 'first_unlock seul laisse le jeton partir dans la sauvegarde',
      );
    },
  );

  test('Android chiffre bien ses préférences', () {
    expect(injection, contains('encryptedSharedPreferences: true'));
  });

  test(
    'la migration est appelée au démarrage : changer l’option ne suffit pas '
    'pour les appareils déjà installés',
    () {
      expect(injection, contains('MigrationStockage('));
      // Avant l'enregistrement du panier et des favoris, qui lisent les clés
      // cloisonnées.
      expect(
        injection.indexOf('MigrationStockage('),
        lessThan(injection.indexOf('PanierService(')),
      );
    },
  );
}

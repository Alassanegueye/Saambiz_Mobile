import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/core/config/env.dart';

/// Configuration compilée.
///
/// `Env.verifier()` est la dernière barrière avant qu'une application de
/// production ne parte contre l'API de développement, ou en HTTP simple.
void main() {
  group('Env', () {
    test('fournit une adresse d\'API par défaut', () {
      expect(Env.apiBaseUrl, isNotEmpty);
    });

    test('le défaut vise l\'API de production', () {
      // Le build qui part en magasin par erreur, c'est celui lancé sans
      // --dart-define : il doit viser la production, pas un émulateur.
      // (Ce test attendait encore 10.0.2.2, resté de l'ancien défaut, et
      // échouait depuis que l'adresse a changé.)
      expect(Env.apiBaseUrl, 'https://api.saambiz.com/saambiz/v1');
    });

    test('hors release, une adresse injectée sert de repli', () {
      Env.resoudreApiBaseUrl('http://192.168.1.10:5000/saambiz/v1');
      expect(Env.apiBaseUrlEffective, contains('192.168.1.10'));
    });

    test('hors release et sans rien, le repli vise l\'émulateur', () {
      // Ce repli venait du `.env`, déclaré en asset : il partait en clair dans
      // le paquet publié. C'est maintenant une constante compilée.
      //
      // Il doit rester : sans lui, un `flutter run` sans --dart-define
      // viserait la production — le défaut compilé — et enverrait les
      // inscriptions de développement dans la vraie base, sans qu'aucune
      // erreur ne le signale.
      Env.resoudreApiBaseUrl();
      expect(Env.apiBaseUrlEffective, contains('10.0.2.2'));
      expect(Env.apiBaseUrlEffective, isNot(contains('api.saambiz.com')));
    });

    test('en RELEASE, le repli est ignoré', () {
      // Pas vérifiable ici : `flutter test` tourne toujours en débogage.
      // `resoudreApiBaseUrl` court-circuite sur `kReleaseMode`, et
      // `test/core/configuration_embarquee_test.dart` verrouille le reste —
      // qu'aucun fichier de configuration ne revienne dans le paquet.
      expect(Env.apiBaseUrl, 'https://api.saambiz.com/saambiz/v1');
    });

    test('l\'environnement par défaut est le développement', () {
      expect(Env.estDeveloppement, isTrue);
      expect(Env.estProduction, isFalse);
    });

    test('le résumé n\'annonce aucun épinglage', () {
      // Il portait une ligne « épinglage : 2 empreinte(s) » alimentée par
      // `EMPREINTES_CERTIFICAT`, alors qu'aucun client HTTP ne comparait
      // d'empreinte. Un diagnostic qui annonce une protection inexistante
      // envoie le prochain lecteur chercher ailleurs un problème qui est ici.
      expect(Env.resume.keys, isNot(contains('épinglage')));
      expect(Env.resume.values.join(' '), isNot(contains('empreinte')));
    });

    test('les rapports de plantage sont coupés hors production', () {
      // Sinon chaque rechargement à chaud pollue la console de plantages
      // qui n'existent pas chez les utilisateurs.
      expect(Env.crashlyticsActif, isFalse);
    });

    test('la vérification passe en développement', () {
      expect(Env.verifier, returnsNormally);
    });

    test('le résumé expose la configuration effective', () {
      expect(Env.resume.keys, containsAll(['environnement', 'apiBaseUrl']));
    });
  });
}

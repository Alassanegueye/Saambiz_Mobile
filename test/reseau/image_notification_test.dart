import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/core/services/fcm_service.dart';

/// L'URL de l'image d'une notification arrive dans la CHARGE DU PUSH, pas
/// d'un appel à l'API.
///
/// Qui peut faire émettre un push — clé serveur FCM compromise, ou champ
/// d'image laissé libre dans une campagne — faisait donc émettre à chaque
/// téléphone installé une requête GET vers l'adresse de son choix : autant de
/// sondes involontaires, chacune révélant l'adresse IP d'un utilisateur à un
/// tiers. Le client était en outre un `Dio()` nu, sans aucun délai d'attente,
/// et le contrôle de taille n'arrivait qu'APRÈS le téléchargement.
void main() {
  group('Seuls les hôtes d\'images de l\'API sont acceptés', () {
    test('les deux hôtes déclarés par la CSP de l\'API passent', () {
      // Ce sont ceux que l'API autorise dans son propre `img-src`.
      expect(
        FcmService.urlImageAcceptable(
          'https://res.cloudinary.com/saambiz/image/upload/v1/produit.jpg',
        ),
        isTrue,
      );
      expect(
        FcmService.urlImageAcceptable(
          'https://pub-8b7a4c6cb6554540aad58e7c07baba98.r2.dev/logo.png',
        ),
        isTrue,
      );
    });

    test('un hôte quelconque est refusé', () {
      expect(
        FcmService.urlImageAcceptable('https://attaquant.example/pixel.png'),
        isFalse,
      );
    });

    test('le HTTP simple est refusé', () {
      expect(
        FcmService.urlImageAcceptable('http://res.cloudinary.com/x.jpg'),
        isFalse,
      );
    });

    test('un hôte autorisé glissé dans le nom d\'utilisateur est refusé', () {
      // `https://res.cloudinary.com@attaquant.example/x.jpg` : l'œil lit
      // Cloudinary, le navigateur appelle attaquant.example. Un contrôle par
      // `contains` ou par `startsWith` sur l'URL entière se laisserait
      // prendre ; `Uri.host` non.
      expect(
        FcmService.urlImageAcceptable(
          'https://res.cloudinary.com@attaquant.example/x.jpg',
        ),
        isFalse,
      );
    });

    test('un sous-domaine qui imite un hôte autorisé est refusé', () {
      expect(
        FcmService.urlImageAcceptable(
          'https://res.cloudinary.com.attaquant.example/x.jpg',
        ),
        isFalse,
      );
    });

    test('une absence d\'URL, ou une URL illisible, est refusée', () {
      expect(FcmService.urlImageAcceptable(null), isFalse);
      expect(FcmService.urlImageAcceptable(''), isFalse);
      expect(FcmService.urlImageAcceptable('pas une url'), isFalse);
      expect(FcmService.urlImageAcceptable('javascript:alert(1)'), isFalse);
    });
  });

  group('Le téléchargement est borné', () {
    // Ces bornes vivent dans la construction du client, que rien ne peut
    // atteindre depuis un test sans brancher Firebase. La source est donc lue,
    // comme le fait déjà test/android/config_release_test.dart pour les
    // réglages qui ne sont pas du Dart.
    late String source;

    setUpAll(() {
      source = File('lib/core/services/fcm_service.dart').readAsStringSync();
    });

    test('le client porte ses propres délais d\'attente', () {
      // Un `.timeout()` sur le Future libérait l'appelant mais pas la socket,
      // qui continuait d'empiler des octets en mémoire.
      expect(source, contains('connectTimeout:'));
      expect(source, contains('receiveTimeout:'));
      expect(
        source,
        isNot(contains('await Dio()\n')),
        reason: 'un Dio() nu n\'a aucun délai d\'attente',
      );
    });

    test('la réception est coupée au dépassement, pas contrôlée après', () {
      expect(source, contains('onReceiveProgress:'));
      expect(source, contains('annulation.cancel('));
      expect(source, contains('_kMaxOctetsImage'));
    });

    test('les redirections ne sont pas suivies', () {
      // Sinon une adresse chez un hôte autorisé pourrait rediriger ailleurs
      // après avoir satisfait la liste.
      expect(source, contains('followRedirects: false'));
    });
  });
}

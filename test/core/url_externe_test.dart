import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/core/utils/url_externe.dart';

/// La seule porte de sortie vers le système, et pourquoi elle doit l'être.
///
/// Plusieurs adresses ouvertes par l'application ne viennent pas de son code :
/// le site de la boutique arrive dans la fiche boutique, l'adresse WhatsApp du
/// vendeur arrive d'un appel au backend, et l'adresse de paiement est relayée
/// depuis la réponse d'Orange Money — un TIERS.
///
/// `launchUrl` ouvre ce qu'on lui donne. Un `intent://…#Intent;…;end` renvoyé
/// à la place d'une adresse de paiement fait ouvrir ce lien profond dans une
/// autre application installée, avec les paramètres choisis par celui qui l'a
/// émis ; un `file:///…` fait ouvrir un fichier local.
///
/// Sept appels ouvraient directement, dont deux sans la moindre vérification
/// et cinq sur le seul `uri.hasScheme` — qui est vrai pour `intent:` comme
/// pour `https:`. [UrlExterne] existait déjà, avec sa liste de schémas, et
/// était contournée.
///
/// `http` reste dans la liste : le resserrer casserait des liens légitimes en
/// clair, ce qui sort du cadre « ne casse pas l'existant ». La décision est
/// assumée, pas oubliée.
void main() {
  group('Ce qui doit passer', () {
    test('l’adresse de paiement d’Orange Money passe', () {
      // VÉRIFIÉ PAR UN TEST, PAS PAR RAISONNEMENT : c'est un parcours qui
      // prend de l'argent. Si la liste blanche refusait l'adresse légitime,
      // le vendeur ne pourrait plus régler son abonnement.
      expect(
        UrlExterne.schemeAutorise(
          'https://api.orange.com/orange-money-webpay/dev/v1/webpayment'
          '?token=abc123',
        ),
        isTrue,
      );
      // Wave sert aussi une page de paiement.
      expect(
        UrlExterne.schemeAutorise('https://pay.wave.com/c/cos-123abc'),
        isTrue,
      );
    });

    test('les adresses que l’application ouvre déjà passent', () {
      for (final url in const [
        'https://wa.me/221770000001',
        'https://saambiz.com/b/chez-aissatou',
        'http://exemple.sn/boutique',
        'tel:+221770000001',
        'mailto:contact@saambiz.com',
        'whatsapp://send?phone=221770000001',
      ]) {
        expect(
          UrlExterne.schemeAutorise(url),
          isTrue,
          reason: '$url est une adresse légitime et se retrouve refusée',
        );
      }
    });

    test('le schéma est reconnu quelle que soit sa casse', () {
      expect(UrlExterne.schemeAutorise('HTTPS://saambiz.com'), isTrue);
      expect(UrlExterne.schemeAutorise('Tel:+221770000001'), isTrue);
    });
  });

  group('Ce qui doit être refusé', () {
    test('un lien profond vers une autre application est refusé', () {
      // Le scénario qui justifie le lot : un tiers renvoie ceci à la place
      // d'une adresse de paiement.
      expect(
        UrlExterne.schemeAutorise(
          'intent://scan#Intent;scheme=zxing;package=com.exemple.app;end',
        ),
        isFalse,
      );
      expect(
        UrlExterne.schemeAutorise('market://details?id=com.exemple'),
        isFalse,
      );
      expect(UrlExterne.schemeAutorise('fb://profile/42'), isFalse);
    });

    test('un fichier local est refusé', () {
      expect(UrlExterne.schemeAutorise('file:///etc/passwd'), isFalse);
      expect(
        UrlExterne.schemeAutorise('content://media/external/images/media/1'),
        isFalse,
      );
    });

    test('les schémas qui exécutent ou qui embarquent sont refusés', () {
      expect(UrlExterne.schemeAutorise('javascript:alert(1)'), isFalse);
      expect(
        UrlExterne.schemeAutorise('data:text/html,<script></script>'),
        isFalse,
      );
    });

    test('une adresse sans schéma, vide ou illisible est refusée', () {
      // `uri.hasScheme` était le seul contrôle de cinq des sept appels : il
      // laissait passer tout ce qui précède, et ne rattrapait que ceci.
      expect(UrlExterne.schemeAutorise('saambiz.com/boutique'), isFalse);
      expect(UrlExterne.schemeAutorise(''), isFalse);
      expect(UrlExterne.schemeAutorise('   '), isFalse);
      expect(UrlExterne.schemeAutorise('://pas-une-adresse'), isFalse);
    });

    test('lancer() refuse sans jamais appeler le système', () async {
      // Le refus se décide AVANT `launchUrl` : la porte ne s'entrouvre pas.
      // Sans plugin en test, un appel au système rendrait `false` lui aussi —
      // d'où le contrôle de la décision par `schemeAutorise` ci-dessus, et
      // celui-ci qui vérifie seulement que `lancer` ne lève pas.
      expect(await UrlExterne.lancer('intent://x#Intent;end'), isFalse);
      expect(await UrlExterne.lancer(''), isFalse);
    });
  });

  group('Personne ne contourne la porte', () {
    test('aucun appel direct à launchUrl hors de url_externe.dart', () {
      // C'est l'invariant qui compte dans la durée. Les sept contournements
      // n'étaient pas malveillants : `launchUrl` est la fonction évidente, et
      // rien ne signalait qu'une porte existait. Seul un test le signale.
      final interdit = RegExp(r'\b(canLaunchUrl|launchUrl|launchUrlString)\(');
      final fautifs = <String>[];

      final fichiers =
          Directory('lib')
              .listSync(recursive: true)
              .whereType<File>()
              .where((f) => f.path.endsWith('.dart'))
              .where((f) => !f.path.endsWith('url_externe.dart'))
              .toList()
            ..sort((a, b) => a.path.compareTo(b.path));

      for (final fichier in fichiers) {
        final lignes = fichier.readAsLinesSync();
        for (var i = 0; i < lignes.length; i++) {
          final ligne = lignes[i];
          if (ligne.trimLeft().startsWith('//')) continue;
          if (!interdit.hasMatch(ligne)) continue;
          fautifs.add('  ${fichier.path}:${i + 1} → ${ligne.trim()}');
        }
      }

      expect(
        fautifs,
        isEmpty,
        reason:
            'ces appels ouvrent une adresse sans passer par la liste '
            'blanche :\n${fautifs.join('\n')}',
      );
    });

    test('url_externe.dart est le seul à importer url_launcher', () {
      // Sans cela, l'import reste et le prochain appel direct se réécrit sans
      // rien à franchir.
      final fautifs = <String>[];

      for (final fichier
          in Directory('lib')
              .listSync(recursive: true)
              .whereType<File>()
              .where((f) => f.path.endsWith('.dart'))
              .where((f) => !f.path.endsWith('url_externe.dart'))) {
        if (fichier.readAsStringSync().contains(
          "package:url_launcher/url_launcher.dart",
        )) {
          fautifs.add('  ${fichier.path}');
        }
      }

      expect(
        fautifs,
        isEmpty,
        reason:
            'ces fichiers importent url_launcher directement :\n'
            '${fautifs.join('\n')}',
      );
    });
  });
}

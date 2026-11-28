import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Barrière permanente : la vérification TLS ne doit JAMAIS être désactivée,
/// et aucune protection ne doit être annoncée sans être appliquée.
///
/// Ces deux règles ne se voient ni à l'analyse ni à la compilation. Une ligne
/// `badCertificateCallback: (_, __, ___) => true` posée « le temps de tester
/// contre un proxy » compile, passe l'analyse, passe tous les tests d'écran —
/// et part en production, où elle accepte n'importe quel certificat : jetons,
/// corps de commandes et photos de pièce d'identité redeviennent lisibles et
/// modifiables par un intermédiaire. D'où cette lecture des sources.
void main() {
  late List<File> sources;

  setUpAll(() {
    sources = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();
    expect(sources, isNotEmpty, reason: 'aucune source lue dans lib/');
  });

  /// Les motifs qui désactivent la validation, ou qui permettent de le faire.
  ///
  /// `SecurityContext` et `setTrustedCertificates` ne sont pas des failles en
  /// soi — ils servent aussi à AJOUTER une racine, ce qui est légitime — mais
  /// ils n'ont aucune raison d'apparaître dans cette application, qui parle à
  /// une API publique munie d'un certificat Let's Encrypt. Leur apparition
  /// mérite une relecture, donc un test rouge.
  const interdits = <String, String>{
    'badCertificateCallback':
        'accepte un certificat que le système a refusé — '
            'tout intermédiaire peut alors lire et modifier le trafic',
    'onBadCertificate':
        'même effet que badCertificateCallback, côté dart:io',
    'HttpOverrides':
        'remplace le client HTTP global, y compris sa validation',
    'allowBadCertificates': 'nom explicite',
    'SecurityContext':
        'manipule les racines de confiance : à relire avant de passer',
    'setTrustedCertificates':
        'ajoute une racine de confiance : à relire avant de passer',
  };

  group('La vérification TLS reste active', () {
    for (final entree in interdits.entries) {
      test('aucun « ${entree.key} » dans lib/', () {
        final fautifs = <String>[];
        for (final f in sources) {
          final lignes = f.readAsLinesSync();
          for (var i = 0; i < lignes.length; i++) {
            final ligne = lignes[i];
            // Les commentaires ne font rien : ce fichier-ci et la décision
            // écrite dans env.dart nomment ces motifs exprès.
            final nue = ligne.trimLeft();
            if (nue.startsWith('//') || nue.startsWith('*')) continue;
            if (ligne.contains(entree.key)) {
              fautifs.add('${f.path}:${i + 1}');
            }
          }
        }
        expect(
          fautifs,
          isEmpty,
          reason:
              '${entree.key} : ${entree.value}.\n'
              'Trouvé à : ${fautifs.join(', ')}',
        );
      });
    }
  });

  group('Aucune protection annoncée sans être appliquée', () {
    test('env.dart n\'expose plus de configuration d\'épinglage', () {
      // `EMPREINTES_CERTIFICAT`, `empreintesCertificat` et `epinglageActif`
      // existaient sans qu'aucun client HTTP ne les lise. Les rétablir
      // n'aurait de sens qu'avec une comparaison d'empreinte réelle en face —
      // et la décision écrite dans env.dart explique pourquoi il ne faut pas
      // la poser sur cette infrastructure (Let's Encrypt, 90 jours,
      // intermédiaire tiré au hasard, application déjà publiée).
      final env = File('lib/core/config/env.dart').readAsStringSync();
      final code = env
          .split('\n')
          .where((l) {
            final nue = l.trimLeft();
            return !nue.startsWith('//') && !nue.startsWith('*');
          })
          .join('\n');

      expect(code, isNot(contains('EMPREINTES_CERTIFICAT')));
      expect(code, isNot(contains('epinglageActif')));
      expect(code, isNot(contains('empreintesCertificat')));
    });

    test('la décision sur l\'épinglage reste écrite dans env.dart', () {
      // Le retrait seul invite à le refaire. Ce qui protège le prochain
      // lecteur, c'est le raisonnement laissé sur place.
      final env = File('lib/core/config/env.dart').readAsStringSync();
      expect(env, contains('DÉLIBÉRÉMENT ABSENT'));
      expect(env, contains("Let's Encrypt"));
      expect(env, contains('90 j'));
    });
  });
}

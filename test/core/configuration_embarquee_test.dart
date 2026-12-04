import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Aucun fichier de configuration ne doit partir dans le paquet publié.
///
/// `pubspec.yaml` déclarait `.env` en asset. Un asset part tel quel dans l'APK
/// et dans l'IPA : `unzip app.apk` suffisait à le lire, et c'est ainsi qu'il a
/// été retrouvé dans l'AAB de production et dans l'IPA de l'App Store pendant
/// l'audit des secrets. Rien de sensible n'y était — l'adresse d'un émulateur
/// et deux chemins de routes — mais un fichier nommé `.env` à la racine d'un
/// projet finit toujours par recevoir une clé, posée là par quelqu'un qui
/// croira qu'elle est protégée.
///
/// Ces trois tests sont là pour que le fichier ne revienne pas sans qu'on le
/// remarque. Ils lisent les sources, pas la configuration à l'exécution :
/// `flutter test` ne construit pas de paquet, et c'est la déclaration dans
/// `pubspec.yaml` qui décide de ce qui est embarqué.
void main() {
  group('configuration embarquée', () {
    test('pubspec ne déclare aucun fichier d\'environnement en asset', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();

      // La section `assets:` jusqu'à la clé de même niveau qui la suit.
      final section = RegExp(
        r'^  assets:\s*$(.*?)^  [a-z]',
        multiLine: true,
        dotAll: true,
      ).firstMatch(pubspec);

      expect(
        section,
        isNotNull,
        reason: 'section assets introuvable : ce test ne vérifie plus rien',
      );

      final declares = section!
          .group(1)!
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.startsWith('- '))
          .map((l) => l.substring(2).trim())
          .toList();

      expect(
        declares,
        isNotEmpty,
        reason: 'aucun asset lu : la lecture de la section a changé de forme',
      );

      final environnement = declares.where(
        (a) => a == '.env' || a.startsWith('.env') || a.endsWith('.env'),
      );

      expect(
        environnement,
        isEmpty,
        reason:
            'Un fichier d\'environnement est déclaré en asset : il partira en '
            'clair dans l\'APK et dans l\'IPA. La configuration passe par '
            '--dart-define, le repli de développement est dans Env.',
      );
    });

    test('aucun fichier de lib/ ne lit un fichier de configuration', () {
      final fautifs = <String>[];

      for (final f in Directory('lib').listSync(recursive: true)) {
        if (f is! File || !f.path.endsWith('.dart')) continue;
        final source = f.readAsStringSync();
        // L'import, et non le mot : les commentaires qui racontent pourquoi
        // cette lecture a été retirée doivent rester permis.
        if (source.contains("package:flutter_dotenv/")) {
          fautifs.add(f.path);
        }
      }

      expect(
        fautifs,
        isEmpty,
        reason:
            'flutter_dotenv est réimporté dans lib/ : la configuration '
            'redeviendrait un fichier embarqué, lisible dans le paquet.',
      );
    });

    test('le repli de développement n\'est pas l\'adresse de production', () {
      // Le repli vit maintenant en constante dans env.dart. S'il était un jour
      // aligné sur la production, un `flutter run` sans --dart-define
      // enverrait les inscriptions de développement dans la vraie base, sans
      // qu'aucune erreur ne le signale.
      final env = File('lib/core/config/env.dart').readAsStringSync();

      final repli = RegExp(
        r"_apiBaseUrlDeveloppement\s*=\s*'([^']+)'",
      ).firstMatch(env);

      expect(
        repli,
        isNotNull,
        reason: 'le repli de développement a disparu ou changé de nom',
      );

      expect(repli!.group(1), isNot(contains('api.saambiz.com')));
    });
  });
}

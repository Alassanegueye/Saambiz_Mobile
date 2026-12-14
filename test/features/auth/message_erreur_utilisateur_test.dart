import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Ce qu'un message affiché à l'utilisateur n'a pas le droit de contenir.
///
/// Le projet traduit déjà les pannes réseau en phrases lisibles —
/// `messageErreurReseau` est fait pour ça, et le reste de l'application passe
/// par lui. Deux endroits y échappaient, les deux dans `AuthBloc` :
///
/// ```dart
/// emit(AuthFailure(message: 'Erreur lors de la déconnexion : $e'));
/// ```
///
/// `$e` est le `toString()` de l'exception. Un `DioException` y écrit l'adresse
/// complète appelée, le code d'état et parfois un extrait de la réponse : des
/// détails d'implémentation livrés à l'écran d'un vendeur, dans une phrase
/// qu'il ne peut pas comprendre et qui ne lui dit pas quoi faire.
///
/// Le détail n'est pas perdu pour autant : il part par `logErreur`, donc dans
/// le journal système ET dans Crashlytics, là où il sert à quelque chose.
///
/// Lecture des sources, parce que rien d'autre ne voit la différence : les
/// deux formes compilent, les deux passent `flutter analyze`, et seule l'une
/// garde les détails techniques hors de l'écran.
void main() {
  test('aucun message affiché n’interpole une exception', () {
    // Les porteurs de messages destinés à l'utilisateur dans ce projet :
    // le `message:` d'un état d'erreur de bloc, et les trois bannières.
    final porteur = RegExp(
      r'(message:|afficherErreur\(|afficherInfo\(|afficherSucces\()',
    );
    // Une interpolation de l'exception elle-même : `$e`, `${e}`,
    // `${e.toString()}`, `$erreur`, `$err`.
    final exception = RegExp(r'\$\{?(e|erreur|err)\b');

    final fautives = <String>[];

    for (final fichier in _sourcesDeLib()) {
      final lignes = fichier.readAsLinesSync();
      for (var i = 0; i < lignes.length; i++) {
        final ligne = lignes[i];
        if (ligne.trimLeft().startsWith('//')) continue;
        // Une trace de journal DOIT porter le détail : c'est son rôle.
        if (ligne.contains('logDebug') || ligne.contains('logErreur')) continue;
        if (!porteur.hasMatch(ligne)) continue;
        if (!exception.hasMatch(ligne)) continue;
        fautives.add('  ${fichier.path}:${i + 1} → ${ligne.trim()}');
      }
    }

    expect(
      fautives,
      isEmpty,
      reason:
          'ces messages livrent le détail technique à l’écran :\n'
          '${fautives.join('\n')}',
    );
  });

  test(
    'les deux échecs d’AuthBloc disent quoi faire, sans détail technique',
    () {
      // Les deux messages qui portaient `$e`. Ils doivent rester des phrases
      // rédigées : la déconnexion et le changement de compte sont les deux
      // gestes après lesquels l'utilisateur ne sait plus où il en est, et
      // « Erreur lors de la déconnexion : DioException [...] » ne lui apprenait
      // rien.
      final source = File(
        'lib/features/auth/presentation/bloc/auth_bloc.dart',
      ).readAsStringSync();

      expect(
        source,
        isNot(contains(r'Erreur lors de la déconnexion : $e')),
        reason: 'le toString() de l’exception repart à l’écran',
      );
      expect(
        source,
        isNot(contains(r'Erreur lors du changement de compte : $e')),
        reason: 'le toString() de l’exception repart à l’écran',
      );

      // Et le détail doit être journalisé, pas jeté : sans lui, une panne de
      // déconnexion chez un vendeur devient invisible.
      expect(
        source,
        contains('logErreur'),
        reason: 'le détail de la panne n’est remonté nulle part',
      );
    },
  );
}

/// Tous les fichiers Dart de `lib/`, dans un ordre stable.
List<File> _sourcesDeLib() =>
    Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList()
      ..sort((a, b) => a.path.compareTo(b.path));

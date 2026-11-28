import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Ce qu'une trace de mise au point n'a pas le droit de porter.
///
/// `journal_sensible.dart` existe pour masquer les valeurs sensibles avant
/// qu'elles n'atteignent le journal, et l'intercepteur HTTP l'appelle
/// correctement. Mais il ne protège que ce qui passe par lui : un `logDebug`
/// écrit à la main dans un datasource ou dans un écran lui échappe
/// entièrement.
///
/// C'est arrivé à l'endroit le plus coûteux possible. `auth_remote_datasource`
/// imprimait le corps de la requête de connexion tel quel — donc le MOT DE
/// PASSE en clair — dans le seul fichier de l'application qui le manipule.
///
/// Ces traces se taisent en version publiée (`logDebug` consulte
/// `kDebugMode`), donc rien ne fuit sur le téléphone d'un client. Mais le mot
/// de passe réel d'un compte de production apparaissait dans `adb logcat`, la
/// console Xcode, un partage d'écran, une capture joint à un rapport de bogue
/// et les traces d'une intégration continue. Un mot de passe réel y reste un
/// mot de passe réel.
///
/// D'où une lecture des sources : ni l'analyseur ni aucun test d'interface ne
/// voit la différence entre `logDebug('$data')` et
/// `logDebug('${masquerDonneesSensibles(data)}')`. Les deux compilent, les
/// deux passent `flutter analyze`, et seule la seconde est sûre.
void main() {
  late List<_Trace> traces;

  setUpAll(() {
    traces = _tracesDeLib();
  });

  test('il y a bien des traces à inspecter', () {
    // Garde-fou du test lui-même : si le balayage ne trouvait plus rien (un
    // dossier renommé, une expression qui ne correspond plus), les deux
    // attentes ci-dessous passeraient sur une liste vide et ne vérifieraient
    // plus rien du tout.
    expect(
      traces.length,
      greaterThan(20),
      reason: 'le balayage de lib/ ne trouve presque aucun appel de journal',
    );
  });

  test('aucune trace ne porte un corps de requête ou de réponse non masqué', () {
    // Ce que l'on cherche : une interpolation qui embarque `data` — `$data`,
    // `${e.response?.data}`, `${options.data}` — sans passer par
    // `masquerDonneesSensibles`. Un corps de requête porte le mot de passe sur
    // la connexion et l'inscription ; un corps de réponse porte le jeton de
    // session et son jeton de renouvellement.
    final corpsInterpole = RegExp(r'\$\{?[^}]*\bdata\b');

    final fautives = traces
        .where((t) => corpsInterpole.hasMatch(t.appel))
        .where((t) => !t.appel.contains('masquer'))
        .toList();

    expect(
      fautives,
      isEmpty,
      reason:
          'ces traces impriment un corps non masqué :\n'
          '${fautives.join('\n')}',
    );
  });

  test('aucune trace ne porte une adresse WhatsApp', () {
    // L'adresse rendue par `/acheteurs/contacter-vendeur-par-whatsapp/…` est
    // une `https://wa.me/<numéro>` : elle CONTIENT le numéro de téléphone du
    // vendeur. Trois traces l'imprimaient, dont la réponse brute entière.
    // L'identifiant du produit suffit à suivre l'appel ; le numéro, non.
    final adresseOuCorps = RegExp(r'\$\{?(url|data)\b');

    final fautives = traces
        .where((t) => t.appel.toLowerCase().contains('whatsapp'))
        .where((t) => adresseOuCorps.hasMatch(t.appel))
        .toList();

    expect(
      fautives,
      isEmpty,
      reason:
          'ces traces impriment un numéro de téléphone :\n'
          '${fautives.join('\n')}',
    );
  });
}

/// Un appel de journal trouvé dans les sources, avec de quoi le retrouver.
class _Trace {
  final String fichier;
  final int ligne;

  /// L'appel, depuis `logDebug(` ou `logErreur(` jusqu'à la fin de la ligne.
  final String appel;

  const _Trace(this.fichier, this.ligne, this.appel);

  @override
  String toString() => '  $fichier:$ligne → $appel';
}

/// Tous les appels de journal de `lib/`, une ligne à la fois.
///
/// Dans ce projet, un appel de journal tient toujours sur une seule ligne :
/// une trace qui s'étalerait sur plusieurs échapperait à ce balayage, et le
/// premier test ci-dessus garde l'ordre de grandeur du total pour qu'un
/// balayage devenu aveugle se remarque.
List<_Trace> _tracesDeLib() {
  final appel = RegExp(r'log(?:Debug|Erreur)\(');
  final traces = <_Trace>[];

  final fichiers =
      Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((f) => f.path.endsWith('.dart'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));

  for (final fichier in fichiers) {
    final lignes = fichier.readAsLinesSync();
    for (var i = 0; i < lignes.length; i++) {
      final ligne = lignes[i];
      // Une ligne de commentaire parle d'un appel, elle n'en est pas un.
      if (ligne.trimLeft().startsWith('//')) continue;
      final trouve = appel.firstMatch(ligne);
      if (trouve == null) continue;
      traces.add(
        _Trace(fichier.path, i + 1, ligne.substring(trouve.start).trim()),
      );
    }
  }

  return traces;
}

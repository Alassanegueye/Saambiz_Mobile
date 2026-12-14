import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/features/notifications/presentation/filtres_notifications.dart';

/// Ce que l'écran Notifications demande au serveur.
///
/// Rien n'est filtré dans le téléphone : la liste arrive par pages de dix,
/// et filtrer la page reçue ne filtrerait que ces dix lignes. Ce qui compte
/// ici, c'est donc la traduction en paramètres d'URL — ce que le serveur
/// reçoit vraiment.
void main() {
  // Un mardi.
  final maintenant = DateTime(2026, 12, 15, 10, 30);

  group('Paramètres envoyés au serveur', () {
    test('au repos, aucun paramètre : l’URL reste celle d’avant', () {
      expect(const FiltresNotifications().parametres(maintenant), isEmpty);
    });

    test('aujourd’hui tient sur un seul jour', () {
      final p = const FiltresNotifications(
        periode: PeriodeNotifications.aujourdhui,
      ).parametres(maintenant);
      expect(p['du'], '2026-12-15');
      expect(p['au'], '2026-12-15');
    });

    test('hier aussi, la veille', () {
      final p = const FiltresNotifications(
        periode: PeriodeNotifications.hier,
      ).parametres(maintenant);
      expect(p['du'], '2026-12-14');
      expect(p['au'], '2026-12-14');
    });

    test('sept jours comptent aujourd’hui, pas huit', () {
      final p = const FiltresNotifications(
        periode: PeriodeNotifications.septJours,
      ).parametres(maintenant);
      expect(p['du'], '2026-12-09');
      expect(p['au'], '2026-12-15');
    });

    test('trente jours de même', () {
      final p = const FiltresNotifications(
        periode: PeriodeNotifications.trenteJours,
      ).parametres(maintenant);
      expect(p['du'], '2026-11-16');
      expect(p['au'], '2026-12-15');
    });

    test('ce mois-ci part du premier du mois', () {
      final p = const FiltresNotifications(
        periode: PeriodeNotifications.ceMois,
      ).parametres(maintenant);
      expect(p['du'], '2026-12-01');
      expect(p['au'], '2026-12-15');
    });

    test('une période personnalisée envoie les dates choisies', () {
      final p = FiltresNotifications(
        periode: PeriodeNotifications.personnalisee,
        du: DateTime(2026, 10, 3),
        au: DateTime(2026, 10, 9),
      ).parametres(maintenant);
      expect(p['du'], '2026-10-03');
      expect(p['au'], '2026-10-09');
    });

    test('une seule borne personnalisée suffit', () {
      final p = FiltresNotifications(
        periode: PeriodeNotifications.personnalisee,
        du: DateTime(2026, 10, 3),
      ).parametres(maintenant);
      expect(p['du'], '2026-10-03');
      expect(p.containsKey('au'), isFalse);
    });

    test('le type part sous le nom que le serveur connaît', () {
      expect(
        const FiltresNotifications(
          type: TypeNotification.nouveauProduit,
        ).parametres(maintenant)['type'],
        'nouveau_produit',
      );
      // « Toutes » ne filtre rien et n'est donc pas envoyé.
      expect(
        const FiltresNotifications(
          type: TypeNotification.tous,
        ).parametres(maintenant).containsKey('type'),
        isFalse,
      );
    });

    test('non lues et recherche, une fois posées', () {
      final p = const FiltresNotifications(
        nonLues: true,
        recherche: '  sucre  ',
      ).parametres(maintenant);
      expect(p['nonLues'], 'true');
      // Les espaces de frappe ne partent pas au serveur.
      expect(p['q'], 'sucre');
    });

    test('une recherche vide de sens n’est pas envoyée', () {
      expect(
        const FiltresNotifications(
          recherche: '   ',
        ).parametres(maintenant).containsKey('q'),
        isFalse,
      );
    });
  });

  group('Ce que l’écran affiche de ses réglages', () {
    test('la pastille compte la feuille, pas la recherche', () {
      const f = FiltresNotifications(
        periode: PeriodeNotifications.hier,
        type: TypeNotification.commande,
        nonLues: true,
        recherche: 'sucre',
      );
      expect(f.nombreDeReglages, 3);
      expect(f.actif, isTrue);
    });

    test('« Tout effacer » n’a de sens que si quelque chose est posé', () {
      expect(const FiltresNotifications().actif, isFalse);
      expect(const FiltresNotifications(nonLues: true).actif, isTrue);
    });

    test('la puce de période dit la plage choisie', () {
      expect(
        FiltresNotifications(
          periode: PeriodeNotifications.personnalisee,
          du: DateTime(2026, 10, 3),
          au: DateTime(2026, 10, 9),
        ).libellePeriode,
        '3/10 – 9/10',
      );
      expect(
        FiltresNotifications(
          periode: PeriodeNotifications.personnalisee,
          du: DateTime(2026, 10, 3),
          au: DateTime(2026, 10, 3),
        ).libellePeriode,
        '3/10',
      );
      expect(
        const FiltresNotifications(
          periode: PeriodeNotifications.septJours,
        ).libellePeriode,
        '7 derniers jours',
      );
      expect(const FiltresNotifications().libellePeriode, isNull);
    });

    test('« Personnalisée » sans date ne peut pas être validée', () {
      expect(
        const FiltresNotifications(
          periode: PeriodeNotifications.personnalisee,
        ).periodeIncomplete,
        isTrue,
      );
      expect(
        FiltresNotifications(
          periode: PeriodeNotifications.personnalisee,
          du: DateTime(2026, 10, 3),
        ).periodeIncomplete,
        isFalse,
      );
    });
  });

  group('Remises à zéro', () {
    const pose = FiltresNotifications(
      periode: PeriodeNotifications.hier,
      type: TypeNotification.commande,
      nonLues: true,
      recherche: 'sucre',
    );

    test('la feuille garde la recherche en cours', () {
      // Elle appartient à l'en-tête, pas à la feuille : la vider depuis la
      // feuille ferait disparaître un réglage que la personne voit ailleurs.
      expect(pose.sansReglages.recherche, 'sucre');
      expect(pose.sansReglages.nombreDeReglages, 0);
    });

    test('« Tout effacer » de l’écran n’en garde rien', () {
      expect(pose.sansRien.actif, isFalse);
    });
  });

  test('copyWith efface une borne quand on la nomme nulle', () {
    final f = FiltresNotifications(
      periode: PeriodeNotifications.personnalisee,
      du: DateTime(2026, 10, 3),
      au: DateTime(2026, 10, 9),
    );
    expect(f.copyWith(du: null).du, isNull);
    // Non nommée, l'autre borne reste.
    expect(f.copyWith(du: null).au, DateTime(2026, 10, 9));
    expect(f.copyWith(nonLues: true).du, DateTime(2026, 10, 3));
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/features/messagerie/presentation/filtres_conversations.dart';

/// Ce que l'écran Messages demande au serveur.
///
/// Rien n'est filtré dans le téléphone : la liste arrive dix par dix, et
/// filtrer la page reçue donnerait une réponse fausse dès la deuxième page.
/// Ces tests portent donc sur la traduction des réglages en paramètres
/// d'URL — c'est tout ce que l'écran décide.
void main() {
  // Un lundi, pour que « cette semaine » et « ce mois-ci » soient lisibles.
  final lundi = DateTime(2026, 12, 14, 10, 30);

  group('Période', () {
    test('au repos, rien ne part', () {
      expect(const FiltresConversations().parametres(lundi), isEmpty);
    });

    test('aujourd’hui borne les deux côtés sur le même jour', () {
      final p = const FiltresConversations(
        periode: PeriodeConversations.aujourdhui,
      ).parametres(lundi);
      expect(p['du'], '2026-12-14');
      expect(p['au'], '2026-12-14');
    });

    test('hier ne garde que la veille', () {
      final p = const FiltresConversations(
        periode: PeriodeConversations.hier,
      ).parametres(lundi);
      expect(p['du'], '2026-12-13');
      expect(p['au'], '2026-12-13');
    });

    test('sept jours incluent aujourd’hui', () {
      // Sept jours, pas huit : du 8 au 14 inclus.
      final p = const FiltresConversations(
        periode: PeriodeConversations.septJours,
      ).parametres(lundi);
      expect(p['du'], '2026-12-08');
      expect(p['au'], '2026-12-14');
    });

    test('ce mois-ci part du premier', () {
      final p = const FiltresConversations(
        periode: PeriodeConversations.ceMois,
      ).parametres(lundi);
      expect(p['du'], '2026-12-01');
      expect(p['au'], '2026-12-14');
    });

    test('personnalisée accepte une seule borne', () {
      final p = FiltresConversations(
        periode: PeriodeConversations.personnalisee,
        du: DateTime(2026, 11, 3),
      ).parametres(lundi);
      expect(p['du'], '2026-11-03');
      expect(p.containsKey('au'), isFalse);
    });

    test('personnalisée sans aucune date ne se valide pas', () {
      const f = FiltresConversations(
        periode: PeriodeConversations.personnalisee,
      );
      expect(f.periodeIncomplete, isTrue);
      expect(f.parametres(lundi), isEmpty);
    });
  });

  group('Interlocuteur, état, recherche', () {
    test('« boutiques » et « clients » partent sous `avec`', () {
      expect(
        const FiltresConversations(avec: AvecQui.boutiques).parametres(lundi),
        {'avec': 'boutique'},
      );
      expect(
        const FiltresConversations(avec: AvecQui.personnes).parametres(lundi),
        {'avec': 'personne'},
      );
    });

    test('« tous » n’envoie rien', () {
      expect(
        const FiltresConversations(avec: AvecQui.tous).parametres(lundi),
        isEmpty,
      );
    });

    test('non lues ne part que lorsqu’il est posé', () {
      expect(const FiltresConversations(nonLues: true).parametres(lundi), {
        'nonLues': 'true',
      });
      expect(
        const FiltresConversations(nonLues: false).parametres(lundi),
        isEmpty,
      );
    });

    test('la recherche part élaguée', () {
      expect(
        const FiltresConversations(recherche: '  sucre  ').parametres(lundi),
        {'q': 'sucre'},
      );
      // Des espaces seuls ne sont pas une recherche.
      expect(
        const FiltresConversations(recherche: '   ').parametres(lundi),
        isEmpty,
      );
    });

    test('les réglages se cumulent dans la même requête', () {
      final p = const FiltresConversations(
        periode: PeriodeConversations.hier,
        avec: AvecQui.boutiques,
        nonLues: true,
        recherche: 'gâteau',
      ).parametres(lundi);
      expect(p, {
        'du': '2026-12-13',
        'au': '2026-12-13',
        'avec': 'boutique',
        'nonLues': 'true',
        'q': 'gâteau',
      });
    });
  });

  group('Ce que l’écran affiche', () {
    test('la pastille compte les réglages de la feuille, pas la recherche', () {
      // La recherche a son propre champ dans l'en-tête : la compter ici
      // ferait paraître un réglage que la feuille ne montre pas.
      expect(
        const FiltresConversations(
          periode: PeriodeConversations.hier,
          avec: AvecQui.boutiques,
          nonLues: true,
          recherche: 'awa',
        ).nombreDeReglages,
        3,
      );
      expect(const FiltresConversations(recherche: 'awa').nombreDeReglages, 0);
    });

    test('une recherche seule rend tout de même la liste filtrée', () {
      expect(const FiltresConversations(recherche: 'awa').actif, isTrue);
      expect(const FiltresConversations().actif, isFalse);
    });

    test('la puce de période porte l’intitulé choisi', () {
      expect(
        const FiltresConversations(
          periode: PeriodeConversations.septJours,
        ).libellePeriode,
        '7 derniers jours',
      );
      expect(const FiltresConversations().libellePeriode, isNull);
    });
  });

  group('Remises à zéro', () {
    const pose = FiltresConversations(
      periode: PeriodeConversations.hier,
      avec: AvecQui.boutiques,
      nonLues: true,
      recherche: 'awa',
    );

    test('« Réinitialiser » garde la recherche en cours', () {
      // Le champ de recherche reste ouvert et rempli à l'écran : l'effacer
      // depuis la feuille, qui ne le montre pas, serait déroutant.
      final r = pose.sansReglages;
      expect(r.recherche, 'awa');
      expect(r.periode, PeriodeConversations.toutes);
      expect(r.avec, AvecQui.tous);
      expect(r.nonLues, isFalse);
    });

    test('« Tout effacer » n’épargne rien', () {
      expect(pose.sansRien, const FiltresConversations());
    });
  });

  group('copyWith', () {
    test('effacer une borne est possible, et ne touche pas l’autre', () {
      // Le piège du sentinel : `du: null` doit vraiment effacer, pendant
      // qu'une borne non nommée reste où elle est.
      final f = FiltresConversations(
        periode: PeriodeConversations.personnalisee,
        du: DateTime(2026, 11, 1),
        au: DateTime(2026, 11, 30),
      );
      final sansDebut = f.copyWith(du: null);
      expect(sansDebut.du, isNull);
      expect(sansDebut.au, DateTime(2026, 11, 30));

      final intact = f.copyWith(nonLues: true);
      expect(intact.du, DateTime(2026, 11, 1));
      expect(intact.au, DateTime(2026, 11, 30));
    });
  });
}

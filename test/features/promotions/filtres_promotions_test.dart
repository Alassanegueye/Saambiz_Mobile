import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/features/promotions/data/models/promotion_model.dart';
import 'package:saambiz/features/promotions/presentation/filtres_promotions.dart';

/// Le filtrage de l'écran Promotions se fait sur la liste déjà reçue.
///
/// Ce fichier retient ce qui se verrait mal à l'œil : la recherche qui
/// ignore les accents, les promotions sans prix normal (donc sans remise
/// connue), celles sans date de fin, et l'ordre de chaque tri.
final maintenant = DateTime(2026, 12, 14, 19, 0);

PromotionModel promo({
  required String id,
  String titre = 'Promotion',
  String? nom,
  double prixPromo = 1000,
  double? prixNormal,
  DateTime? fin,
}) => PromotionModel.fromJson({
  'id': id,
  'titre': titre,
  'description': '',
  'prixPromo': prixPromo,
  'dateFin': fin?.toIso8601String(),
  'produitId': 'produit-$id',
  'produit': {'id': 'produit-$id', 'nom': nom, 'prix': prixNormal},
});

List<String> idsDe(List<PromotionModel> liste) =>
    liste.map((p) => p.id).toList();

List<String> filtrer(List<PromotionModel> liste, FiltresPromotions filtres) =>
    idsDe(appliquerFiltres(liste, filtres, maintenant: maintenant));

void main() {
  group('la liste de référence, sans aucun réglage', () {
    test('une promotion terminée n’est jamais affichée', () {
      final liste = [
        promo(id: 'finie', fin: maintenant.subtract(const Duration(hours: 1))),
        promo(id: 'en-cours', fin: maintenant.add(const Duration(days: 2))),
      ];

      expect(filtrer(liste, const FiltresPromotions()), ['en-cours']);
    });

    test('les plus pressées d’abord, celles sans échéance en dernier', () {
      final liste = [
        promo(id: 'sans-fin'),
        promo(id: 'dans-9-jours', fin: maintenant.add(const Duration(days: 9))),
        promo(id: 'demain', fin: maintenant.add(const Duration(days: 1))),
      ];

      expect(filtrer(liste, const FiltresPromotions()), [
        'demain',
        'dans-9-jours',
        'sans-fin',
      ]);
    });
  });

  group('recherche', () {
    final liste = [
      promo(id: 'kit', nom: 'kit lèvre'),
      promo(id: 'huile', nom: 'Johnson\'s Baby Huile pour bébé'),
      promo(id: 'serum', nom: 'lip serum'),
      promo(id: 'carmex', titre: 'Promotion Carmex', nom: null),
    ];

    test('les accents et la casse ne gênent pas', () {
      expect(filtrer(liste, const FiltresPromotions(recherche: 'LEVRE')), [
        'kit',
      ]);
      expect(filtrer(liste, const FiltresPromotions(recherche: 'bébé')), [
        'huile',
      ]);
    });

    test('un morceau de mot suffit', () {
      expect(filtrer(liste, const FiltresPromotions(recherche: 'lip')), [
        'serum',
      ]);
    });

    test('le titre de l’offre est cherché aussi', () {
      expect(filtrer(liste, const FiltresPromotions(recherche: 'carmex')), [
        'carmex',
      ]);
    });

    test('des espaces seuls ne filtrent rien', () {
      expect(
        filtrer(liste, const FiltresPromotions(recherche: '   ')).length,
        4,
      );
    });
  });

  group('réduction', () {
    final liste = [
      promo(id: 'dix', prixPromo: 900, prixNormal: 1000),
      promo(id: 'trente', prixPromo: 700, prixNormal: 1000),
      promo(id: 'soixante', prixPromo: 400, prixNormal: 1000),
      promo(id: 'inconnue', prixPromo: 700),
    ];

    test('le palier garde la remise demandée et au-delà', () {
      expect(filtrer(liste, const FiltresPromotions(remiseMin: 30)), [
        'trente',
        'soixante',
      ]);
      expect(filtrer(liste, const FiltresPromotions(remiseMin: 50)), [
        'soixante',
      ]);
    });

    test('sans prix normal, la remise est inconnue : elle est écartée', () {
      expect(
        filtrer(liste, const FiltresPromotions(remiseMin: 15)),
        isNot(contains('inconnue')),
      );
      // Mais sans palier, elle reste bien dans la liste.
      expect(filtrer(liste, const FiltresPromotions()), contains('inconnue'));
    });
  });

  group('prix', () {
    final liste = [
      promo(id: 'a', prixPromo: 500),
      promo(id: 'b', prixPromo: 1000),
      promo(id: 'c', prixPromo: 2000),
    ];

    test('les bornes sont inclusives', () {
      expect(
        filtrer(liste, const FiltresPromotions(prixMin: 500, prixMax: 1000)),
        ['a', 'b'],
      );
    });

    test('une seule borne suffit', () {
      expect(filtrer(liste, const FiltresPromotions(prixMin: 1000)), [
        'b',
        'c',
      ]);
      expect(filtrer(liste, const FiltresPromotions(prixMax: 1000)), [
        'a',
        'b',
      ]);
    });
  });

  group('fin de la promotion', () {
    final liste = [
      promo(id: 'ce-soir', fin: maintenant.add(const Duration(hours: 5))),
      promo(id: 'dans-2-jours', fin: maintenant.add(const Duration(days: 2))),
      promo(id: 'dans-9-jours', fin: maintenant.add(const Duration(days: 9))),
      promo(id: 'sans-fin'),
    ];

    test('les dernières heures', () {
      expect(
        filtrer(
          liste,
          const FiltresPromotions(fin: FinPromotions.dernieresHeures),
        ),
        ['ce-soir'],
      );
    });

    test('moins de trois jours', () {
      expect(
        filtrer(
          liste,
          const FiltresPromotions(fin: FinPromotions.moinsDeTroisJours),
        ),
        ['ce-soir', 'dans-2-jours'],
      );
    });

    test('une promotion sans échéance ne se termine pas « cette semaine »', () {
      expect(
        filtrer(
          liste,
          const FiltresPromotions(fin: FinPromotions.cetteSemaine),
        ),
        isNot(contains('sans-fin')),
      );
    });
  });

  group('tri', () {
    final liste = [
      promo(id: 'cher', prixPromo: 2000, prixNormal: 2200),
      promo(id: 'bon-marche', prixPromo: 500, prixNormal: 1000),
      promo(id: 'moyen', prixPromo: 1000, prixNormal: 1200),
    ];

    test('remise la plus forte d’abord', () {
      expect(
        filtrer(liste, const FiltresPromotions(tri: TriPromotions.remiseForte)),
        ['bon-marche', 'moyen', 'cher'],
      );
    });

    test('prix croissant, puis décroissant', () {
      expect(
        filtrer(
          liste,
          const FiltresPromotions(tri: TriPromotions.prixCroissant),
        ),
        ['bon-marche', 'moyen', 'cher'],
      );
      expect(
        filtrer(
          liste,
          const FiltresPromotions(tri: TriPromotions.prixDecroissant),
        ),
        ['cher', 'moyen', 'bon-marche'],
      );
    });

    test('une remise inconnue passe derrière celles qui sont connues', () {
      final avecInconnue = [promo(id: 'inconnue', prixPromo: 100), ...liste];
      expect(
        filtrer(
          avecInconnue,
          const FiltresPromotions(tri: TriPromotions.remiseForte),
        ).last,
        'inconnue',
      );
    });
  });

  group('état des réglages', () {
    test('l’écran s’ouvre sans aucun filtre actif', () {
      const vierge = FiltresPromotions();
      expect(vierge.actif, isFalse);
      expect(vierge.nombreDeReglages, 0);
      expect(vierge.libellePrix, isNull);
    });

    test('chaque réglage se compte, la recherche à part', () {
      const avecRecherche = FiltresPromotions(recherche: 'lip');
      expect(avecRecherche.actif, isTrue);
      expect(avecRecherche.nombreDeReglages, 0);

      const deuxReglages = FiltresPromotions(
        remiseMin: 30,
        fin: FinPromotions.cetteSemaine,
      );
      expect(deuxReglages.nombreDeReglages, 2);
    });

    test('la puce Prix dit ce qui est demandé', () {
      expect(
        const FiltresPromotions(prixMin: 500, prixMax: 2000).libellePrix,
        '500 – 2000',
      );
      expect(const FiltresPromotions(prixMin: 500).libellePrix, 'Dès 500');
      expect(
        const FiltresPromotions(prixMax: 2000).libellePrix,
        'Jusqu’à 2000',
      );
    });

    test('réinitialiser la feuille garde la recherche en cours', () {
      const reglages = FiltresPromotions(
        recherche: 'lip',
        remiseMin: 50,
        prixMin: 500,
        tri: TriPromotions.prixCroissant,
      );

      final remis = reglages.sansReglages;
      expect(remis.recherche, 'lip');
      expect(remis.nombreDeReglages, 0);
      expect(remis.prixMin, isNull);
    });

    test('copyWith retire une borne de prix quand on la vide', () {
      const avecPrix = FiltresPromotions(prixMin: 500, prixMax: 2000);
      final sansMin = avecPrix.copyWith(prixMin: null);
      expect(sansMin.prixMin, isNull);
      expect(sansMin.prixMax, 2000);
    });
  });
}

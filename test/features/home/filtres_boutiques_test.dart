import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/features/home/presentation/filtres_boutiques.dart';

/// Le tri et les filtres d'une liste de boutiques se font sur place, sur la
/// section déjà reçue.
///
/// Ce fichier retient ce qui se verrait mal à l'œil : l'ordre d'origine
/// qu'on ne doit pas perdre, les boutiques sans note ni distance qui ne
/// doivent pas remonter devant les autres, les villes multiples d'un même
/// vendeur, et les choix qu'il ne faut pas proposer quand la donnée manque.

Map<String, dynamic> boutique({
  required String nom,
  String? categorie,
  String? localisation,
  String? slogan,
  bool verifiee = false,
  num? note,
  num? nombreAvis,
  num? distanceKm,
}) => {
  'id': 'b-$nom',
  'nom': nom,
  if (categorie != null) 'categorie': categorie,
  if (localisation != null) 'localisation': localisation,
  if (slogan != null) 'slogan': slogan,
  'verifiee': verifiee,
  if (note != null) 'note': note,
  if (nombreAvis != null) 'nombreAvis': nombreAvis,
  if (distanceKm != null) 'distanceKm': distanceKm,
};

List<String> nomsDe(List<Map<String, dynamic>> liste) =>
    liste.map((b) => b['nom'] as String).toList();

void main() {
  final teranga = boutique(
    nom: 'Teranga Style',
    categorie: 'Mode femme',
    localisation: 'Dakar',
    verifiee: true,
    note: 4.8,
    nombreAvis: 12,
    distanceKm: 2.4,
  );
  final abc = boutique(
    nom: 'ABC Électro',
    categorie: 'Électronique',
    localisation: 'Thiès',
    note: 3.9,
    nombreAvis: 4,
    distanceKm: 70,
  );
  final zig = boutique(
    nom: 'Zig Déco',
    categorie: 'Maison',
    localisation: 'Dakar, Saint-Louis ( Sor )',
    verifiee: true,
  );
  final liste = [teranga, abc, zig];

  group('appliquerFiltresBoutiques — ordre', () {
    test('le tri par défaut garde l’ordre envoyé par le serveur', () {
      // Pour « Vos boutiques suivies » cet ordre est celui des abonnements,
      // du plus récent au plus ancien : il ne se recalcule pas ici.
      expect(
        nomsDe(appliquerFiltresBoutiques(liste, const FiltresBoutiques())),
        ['Teranga Style', 'ABC Électro', 'Zig Déco'],
      );
    });

    test('le tri par nom ignore les accents et la casse', () {
      expect(
        nomsDe(
          appliquerFiltresBoutiques(
            liste,
            const FiltresBoutiques(tri: TriBoutiques.nomAZ),
          ),
        ),
        ['ABC Électro', 'Teranga Style', 'Zig Déco'],
      );
      expect(
        nomsDe(
          appliquerFiltresBoutiques(
            liste,
            const FiltresBoutiques(tri: TriBoutiques.nomZA),
          ),
        ),
        ['Zig Déco', 'Teranga Style', 'ABC Électro'],
      );
    });

    test('une boutique sans avis passe derrière les boutiques notées', () {
      expect(
        nomsDe(
          appliquerFiltresBoutiques(
            liste,
            const FiltresBoutiques(tri: TriBoutiques.mieuxNotees),
          ),
        ),
        ['Teranga Style', 'ABC Électro', 'Zig Déco'],
      );
    });

    test('une note annoncée sans aucun avis ne compte pas', () {
      // Le serveur n'envoie `note` que pour « Les mieux notées » ; une note
      // à 0 avis serait une moyenne sur rien.
      final sansAvis = boutique(nom: 'Neuve', note: 5, nombreAvis: 0);
      final avecAvis = boutique(nom: 'Connue', note: 4.1, nombreAvis: 30);
      expect(
        nomsDe(
          appliquerFiltresBoutiques(
            [sansAvis, avecAvis],
            const FiltresBoutiques(tri: TriBoutiques.mieuxNotees),
          ),
        ),
        ['Connue', 'Neuve'],
      );
    });

    test('une distance inconnue ne vaut pas « très loin »', () {
      expect(
        nomsDe(
          appliquerFiltresBoutiques(
            liste,
            const FiltresBoutiques(tri: TriBoutiques.plusProches),
          ),
        ),
        ['Teranga Style', 'ABC Électro', 'Zig Déco'],
      );
    });
  });

  group('appliquerFiltresBoutiques — filtres', () {
    test('la recherche porte sur le nom, la catégorie et la ville', () {
      expect(
        nomsDe(
          appliquerFiltresBoutiques(
            liste,
            const FiltresBoutiques(recherche: 'thies'),
          ),
        ),
        ['ABC Électro'],
      );
      expect(
        nomsDe(
          appliquerFiltresBoutiques(
            liste,
            const FiltresBoutiques(recherche: 'ELECTRO'),
          ),
        ),
        ['ABC Électro'],
      );
    });

    test('la recherche trouve aussi dans le slogan', () {
      final avecSlogan = boutique(nom: 'Chez Fatou', slogan: 'Thiéboudienne');
      expect(
        nomsDe(
          appliquerFiltresBoutiques(
            [avecSlogan, abc],
            const FiltresBoutiques(recherche: 'thieb'),
          ),
        ),
        ['Chez Fatou'],
      );
    });

    test('le filtre de catégorie ne garde que celle-là', () {
      expect(
        nomsDe(
          appliquerFiltresBoutiques(
            liste,
            const FiltresBoutiques(categorie: 'Maison'),
          ),
        ),
        ['Zig Déco'],
      );
    });

    test('une boutique qui dessert plusieurs villes répond pour chacune', () {
      expect(
        nomsDe(
          appliquerFiltresBoutiques(
            liste,
            const FiltresBoutiques(ville: 'Saint-Louis ( Sor )'),
          ),
        ),
        ['Zig Déco'],
      );
      expect(
        nomsDe(
          appliquerFiltresBoutiques(
            liste,
            const FiltresBoutiques(ville: 'Dakar'),
          ),
        ),
        ['Teranga Style', 'Zig Déco'],
      );
    });

    test('« vérifiées » ne garde que les boutiques au badge', () {
      expect(
        nomsDe(
          appliquerFiltresBoutiques(
            liste,
            const FiltresBoutiques(verifieesSeulement: true),
          ),
        ),
        ['Teranga Style', 'Zig Déco'],
      );
    });

    test('les filtres se cumulent et se trient ensemble', () {
      final retenues = appliquerFiltresBoutiques(
        liste,
        const FiltresBoutiques(
          ville: 'Dakar',
          verifieesSeulement: true,
          tri: TriBoutiques.nomAZ,
        ),
      );
      expect(nomsDe(retenues), ['Teranga Style', 'Zig Déco']);
    });

    test('la liste reçue n’est pas modifiée', () {
      final depart = [...liste];
      appliquerFiltresBoutiques(
        liste,
        const FiltresBoutiques(tri: TriBoutiques.nomZA),
      );
      expect(nomsDe(liste), nomsDe(depart));
    });
  });

  group('FiltresBoutiques', () {
    test('rien de réglé au départ', () {
      const filtres = FiltresBoutiques();
      expect(filtres.actif, isFalse);
      expect(filtres.nombreDeReglages, 0);
    });

    test('une recherche rend les filtres actifs sans compter un réglage', () {
      // La pastille du bouton ne doit pas s'allumer parce qu'on tape dans la
      // recherche : elle compte ce que la feuille a posé.
      const filtres = FiltresBoutiques(recherche: 'dakar');
      expect(filtres.actif, isTrue);
      expect(filtres.nombreDeReglages, 0);
    });

    test('une recherche faite d’espaces ne compte pas', () {
      expect(const FiltresBoutiques(recherche: '   ').actif, isFalse);
    });

    test('chaque réglage compte pour un', () {
      const filtres = FiltresBoutiques(
        tri: TriBoutiques.nomAZ,
        categorie: 'Maison',
        ville: 'Dakar',
        verifieesSeulement: true,
      );
      expect(filtres.nombreDeReglages, 4);
    });

    test('copyWith remet une catégorie ou une ville à « toutes »', () {
      const filtres = FiltresBoutiques(categorie: 'Maison', ville: 'Dakar');
      expect(filtres.copyWith(categorie: null).categorie, isNull);
      expect(filtres.copyWith(categorie: null).ville, 'Dakar');
      expect(filtres.copyWith(ville: null).ville, isNull);
      expect(filtres.copyWith(ville: null).categorie, 'Maison');
    });

    test('copyWith sans argument ne change rien', () {
      const filtres = FiltresBoutiques(
        recherche: 'dakar',
        categorie: 'Maison',
        ville: 'Thiès',
        tri: TriBoutiques.nomAZ,
        verifieesSeulement: true,
      );
      final copie = filtres.copyWith();
      expect(copie.recherche, 'dakar');
      expect(copie.categorie, 'Maison');
      expect(copie.ville, 'Thiès');
      expect(copie.tri, TriBoutiques.nomAZ);
      expect(copie.verifieesSeulement, isTrue);
    });

    test('sansReglages garde la recherche en cours', () {
      const filtres = FiltresBoutiques(
        recherche: 'dakar',
        categorie: 'Maison',
        tri: TriBoutiques.nomZA,
        verifieesSeulement: true,
      );
      final nettoye = filtres.sansReglages;
      expect(nettoye.recherche, 'dakar');
      expect(nettoye.nombreDeReglages, 0);
      expect(nettoye.tri, TriBoutiques.defaut);
    });
  });

  group('les choix proposés viennent des boutiques affichées', () {
    test('les catégories présentes, sans doublon ni casse', () {
      final doublon = boutique(nom: 'Autre', categorie: 'mode femme');
      expect(categoriesDisponibles([...liste, doublon]), [
        'Électronique',
        'Maison',
        'Mode femme',
      ]);
    });

    test('à défaut de catégorie, le slogan tient lieu d’étiquette', () {
      // C'est ce que la carte affiche : le filtre doit porter sur ce que le
      // client lit, pas sur un champ qu'il ne voit nulle part.
      final sansCategorie = boutique(nom: 'Chez Fatou', slogan: 'Restaurant');
      expect(categoriesDisponibles([sansCategorie]), ['Restaurant']);
    });

    test('les villes présentes, chaque ville d’une liste comptant à part', () {
      expect(villesDisponibles(liste), [
        'Dakar',
        'Saint-Louis ( Sor )',
        'Thiès',
      ]);
    });

    test('une localisation vide n’ajoute pas de choix', () {
      expect(villesDisponibles([boutique(nom: 'Sans lieu')]), isEmpty);
      expect(villesDisponibles([boutique(nom: 'Vide', localisation: '  ')]),
          isEmpty);
    });

    test('pas de tri par note ni par distance quand la donnée manque', () {
      final brutes = [
        boutique(nom: 'Une', categorie: 'Maison'),
        boutique(nom: 'Deux', categorie: 'Maison'),
      ];
      expect(trisDisponibles(brutes), [
        TriBoutiques.defaut,
        TriBoutiques.nomAZ,
        TriBoutiques.nomZA,
      ]);
    });

    test('les tris en plus apparaissent dès qu’une boutique les porte', () {
      expect(trisDisponibles(liste), [
        TriBoutiques.defaut,
        TriBoutiques.nomAZ,
        TriBoutiques.nomZA,
        TriBoutiques.mieuxNotees,
        TriBoutiques.plusProches,
      ]);
    });

    test('le tri d’origine porte le nom de sa section', () {
      expect(libelleTriDefaut('suivies'), 'Suivies récemment');
      expect(libelleTriDefaut('proches'), 'Les plus proches');
      expect(libelleTriDefaut('meilleures'), 'Les mieux notées');
      expect(libelleTriDefaut('nouvelles'), 'Les plus récentes');
      expect(libelleTriDefaut('inconnue'), 'Ordre conseillé');
      expect(libelleTriDefaut(null), 'Ordre conseillé');
    });
  });
}

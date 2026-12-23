import '../../../core/utils/texte.dart';

/// Dans quel ordre présenter une liste de boutiques.
///
/// [defaut] garde l'ordre dans lequel le serveur a envoyé la section : les
/// plus récemment suivies pour « Vos boutiques suivies », les plus proches
/// pour « Près de chez vous », les mieux notées pour « Les mieux notées ».
/// Cet ordre-là porte un sens que l'application ne saurait pas recalculer —
/// c'est pourquoi il reste le choix d'ouverture, et pourquoi son libellé
/// change avec la section ([libelleTriDefaut]).
enum TriBoutiques {
  defaut('Ordre conseillé'),
  nomAZ('Nom (A → Z)'),
  nomZA('Nom (Z → A)'),
  mieuxNotees('Mieux notées'),
  plusProches('Les plus proches');

  final String libelle;
  const TriBoutiques(this.libelle);
}

/// Ce que [TriBoutiques.defaut] veut dire dans la section [cle], telle que
/// le serveur la nomme (`accueil.service.js`).
///
/// « Ordre conseillé » ne dit rien à personne ; « Suivies récemment » dit
/// exactement ce que l'écran fait, et évite au client de se demander
/// pourquoi ses boutiques ne sont pas par ordre alphabétique.
String libelleTriDefaut(String? cle) => switch (cle) {
  'suivies' => 'Suivies récemment',
  'proches' => 'Les plus proches',
  'meilleures' => 'Les mieux notées',
  'nouvelles' => 'Les plus récentes',
  'pourVous' || 'aDecouvrir' => 'Sélection pour vous',
  _ => 'Ordre conseillé',
};

const Object _nonFourni = Object();

/// Ce que l'écran d'une liste de boutiques filtre, et dans quel ordre il
/// range le reste.
///
/// Tout se joue sur la liste déjà reçue : une section arrive d'un seul
/// tenant, sans pagination. Filtrer ici ne coûte donc aucun aller-retour.
class FiltresBoutiques {
  /// Cherché dans le nom, la catégorie, la ville et le slogan ; accents et
  /// casse ignorés.
  final String recherche;
  final TriBoutiques tri;

  /// Catégorie exacte, telle que le serveur l'écrit. Nulle : toutes.
  final String? categorie;

  /// Ville exacte. Une boutique qui en déclare plusieurs
  /// (« Dakar, Saint-Louis ») répond pour chacune.
  final String? ville;

  /// N'afficher que les boutiques au badge de confiance.
  final bool verifieesSeulement;

  const FiltresBoutiques({
    this.recherche = '',
    this.tri = TriBoutiques.defaut,
    this.categorie,
    this.ville,
    this.verifieesSeulement = false,
  });

  /// Vrai dès qu'un réglage s'écarte de l'écran tel qu'il s'ouvre.
  bool get actif =>
      recherche.trim().isNotEmpty || nombreDeReglages > 0;

  /// Les réglages posés dans la feuille, la recherche exclue : c'est le
  /// nombre qui s'affiche en pastille sur le bouton « Filtrer ».
  int get nombreDeReglages =>
      (tri != TriBoutiques.defaut ? 1 : 0) +
      (categorie != null ? 1 : 0) +
      (ville != null ? 1 : 0) +
      (verifieesSeulement ? 1 : 0);

  FiltresBoutiques copyWith({
    String? recherche,
    TriBoutiques? tri,
    Object? categorie = _nonFourni,
    Object? ville = _nonFourni,
    bool? verifieesSeulement,
  }) {
    return FiltresBoutiques(
      recherche: recherche ?? this.recherche,
      tri: tri ?? this.tri,
      categorie: identical(categorie, _nonFourni)
          ? this.categorie
          : categorie as String?,
      ville: identical(ville, _nonFourni) ? this.ville : ville as String?,
      verifieesSeulement: verifieesSeulement ?? this.verifieesSeulement,
    );
  }

  /// Les réglages de la feuille, remis à zéro ; la recherche en cours reste.
  FiltresBoutiques get sansReglages => FiltresBoutiques(recherche: recherche);
}

/// Une boutique telle que le serveur la décrit, lue sans risque.
String _texte(Map<String, dynamic> b, String cle) =>
    (b[cle] ?? '').toString().trim();

/// Les villes qu'une boutique dessert.
///
/// Le champ est libre : « Dakar », mais aussi « Dakar, Saint-Louis ( Sor ) ».
/// Un vendeur qui livre dans deux villes doit se retrouver dans le filtre
/// de chacune, pas dans un troisième choix bâtard qui les mélange.
List<String> villesDe(Map<String, dynamic> boutique) {
  final brut = _texte(boutique, 'localisation');
  if (brut.isEmpty) return const [];
  return brut
      .split(RegExp(r'[,/;]'))
      .map((v) => v.trim())
      .where((v) => v.isNotEmpty)
      .toList(growable: false);
}

/// La catégorie affichée sur la carte : celle du serveur, à défaut le
/// slogan — exactement ce que [CarteBoutiqueGrille] montre, pour que le
/// filtre porte sur ce que le client lit.
String categorieDe(Map<String, dynamic> boutique) {
  final categorie = _texte(boutique, 'categorie');
  return categorie.isNotEmpty ? categorie : _texte(boutique, 'slogan');
}

/// Les valeurs réellement présentes dans [boutiques], sans doublon, rangées
/// par ordre alphabétique.
///
/// Les choix du filtre se déduisent des boutiques affichées : proposer
/// « Mode femme » dans une liste qui n'en contient aucune ne mène qu'à un
/// écran vide.
List<String> valeursDisponibles(
  List<Map<String, dynamic>> boutiques,
  List<String> Function(Map<String, dynamic>) extraire,
) {
  // Rangées par forme pliée (sans accents ni casse) pour que « Été » et
  // « été » ne fassent qu'un seul choix, mais affichées telles qu'écrites.
  final parCle = <String, String>{};
  for (final b in boutiques) {
    for (final valeur in extraire(b)) {
      parCle.putIfAbsent(plierTexte(valeur), () => valeur);
    }
  }
  final valeurs = parCle.values.toList();
  valeurs.sort(
    (a, b) => plierTexte(a).compareTo(plierTexte(b)),
  );
  return valeurs;
}

/// Les catégories proposées par le filtre.
List<String> categoriesDisponibles(List<Map<String, dynamic>> boutiques) =>
    valeursDisponibles(boutiques, (b) {
      final c = categorieDe(b);
      return c.isEmpty ? const [] : [c];
    });

/// Les villes proposées par le filtre.
List<String> villesDisponibles(List<Map<String, dynamic>> boutiques) =>
    valeursDisponibles(boutiques, villesDe);

/// Les tris qui ont un sens pour [boutiques].
///
/// « Mieux notées » n'est proposé que si au moins une boutique porte une
/// note, « Les plus proches » que si le serveur a calculé des distances —
/// il ne le fait que lorsque le client a autorisé sa position. Un tri
/// proposé sur des données absentes ne range rien et fait douter de tout
/// l'écran.
List<TriBoutiques> trisDisponibles(List<Map<String, dynamic>> boutiques) {
  final avecNote = boutiques.any((b) => _note(b) != null);
  final avecDistance = boutiques.any((b) => b['distanceKm'] is num);
  return [
    TriBoutiques.defaut,
    TriBoutiques.nomAZ,
    TriBoutiques.nomZA,
    if (avecNote) TriBoutiques.mieuxNotees,
    if (avecDistance) TriBoutiques.plusProches,
  ];
}

/// La note d'une boutique, ou `null` si personne ne l'a notée.
///
/// Une boutique sans avis n'est pas une boutique mal notée : elle passe
/// derrière les notées, jamais devant celles à une étoile.
double? _note(Map<String, dynamic> boutique) {
  final note = boutique['note'];
  final nombre = boutique['nombreAvis'];
  if (note is! num || note <= 0) return null;
  if (nombre is num && nombre <= 0) return null;
  return note.toDouble();
}

/// Les boutiques à afficher : celles qui passent [filtres], dans l'ordre
/// demandé.
List<Map<String, dynamic>> appliquerFiltresBoutiques(
  List<Map<String, dynamic>> boutiques,
  FiltresBoutiques filtres,
) {
  final recherche = filtres.recherche.trim();
  final categorie = filtres.categorie == null
      ? null
      : plierTexte(filtres.categorie!);
  final ville = filtres.ville == null ? null : plierTexte(filtres.ville!);

  final retenues = boutiques.where((b) {
    if (recherche.isNotEmpty) {
      final champs = [
        _texte(b, 'nom'),
        _texte(b, 'categorie'),
        _texte(b, 'localisation'),
        _texte(b, 'slogan'),
      ];
      if (!champs.any((v) => contientRecherche(v, recherche))) return false;
    }

    if (categorie != null && plierTexte(categorieDe(b)) != categorie) {
      return false;
    }

    if (ville != null && !villesDe(b).any((v) => plierTexte(v) == ville)) {
      return false;
    }

    if (filtres.verifieesSeulement && b['verifiee'] != true) return false;

    return true;
  }).toList();

  // L'ordre d'origine ne se recalcule pas : on le laisse tel quel.
  if (filtres.tri != TriBoutiques.defaut) {
    retenues.sort((a, b) => _comparer(a, b, filtres.tri));
  }
  return retenues;
}

int _comparer(
  Map<String, dynamic> a,
  Map<String, dynamic> b,
  TriBoutiques tri,
) {
  switch (tri) {
    case TriBoutiques.defaut:
      return 0;
    case TriBoutiques.nomAZ:
      return plierTexte(_texte(a, 'nom')).compareTo(plierTexte(_texte(b, 'nom')));
    case TriBoutiques.nomZA:
      return plierTexte(_texte(b, 'nom')).compareTo(plierTexte(_texte(a, 'nom')));
    case TriBoutiques.mieuxNotees:
      final na = _note(a), nb = _note(b);
      if (na == null) return nb == null ? 0 : 1;
      if (nb == null) return -1;
      return nb.compareTo(na);
    case TriBoutiques.plusProches:
      final da = a['distanceKm'], db = b['distanceKm'];
      // Une distance inconnue ne vaut pas « très loin » : elle passe après,
      // sans prétendre être comparée.
      if (da is! num) return db is num ? 1 : 0;
      if (db is! num) return -1;
      return da.compareTo(db);
  }
}

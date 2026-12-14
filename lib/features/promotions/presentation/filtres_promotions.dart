import '../../../core/utils/texte.dart';
import '../data/models/promotion_model.dart';

/// Dans quel ordre présenter les promotions.
enum TriPromotions {
  /// L'ordre d'origine de l'écran : ce qui se termine le plus tôt d'abord.
  finProche('Fin proche'),
  remiseForte('Remise forte'),
  prixCroissant('Prix croissant'),
  prixDecroissant('Prix décroissant');

  final String libelle;
  const TriPromotions(this.libelle);
}

/// « Il me reste combien de temps pour en profiter ? »
enum FinPromotions {
  peuImporte('Peu importe', null),
  dernieresHeures('Dernières heures', Duration(hours: 24)),
  moinsDeTroisJours('Moins de 3 jours', Duration(days: 3)),
  cetteSemaine('Cette semaine', Duration(days: 7));

  final String libelle;

  /// Le temps qu'il doit rester, au plus. Nul : aucune limite.
  final Duration? delai;

  const FinPromotions(this.libelle, this.delai);
}

/// Les paliers de remise proposés. 0 veut dire « toutes ».
const paliersRemise = <int>[0, 15, 30, 50];

String libellePalierRemise(int palier) =>
    palier == 0 ? 'Toutes' : '-$palier % et +';

const Object _nonFourni = Object();

/// Ce que l'écran Promotions filtre, et dans quel ordre il range le reste.
///
/// Tout se joue sur la liste déjà reçue : `GET /promotions/actives` renvoie
/// les promotions en cours d'un seul tenant, sans pagination. Filtrer ici
/// est donc immédiat et ne coûte aucun aller-retour. Le jour où le volume
/// l'exigera, ces mêmes critères partiront en paramètres d'URL sans que
/// l'écran change.
class FiltresPromotions {
  /// Cherché dans le nom du produit et dans le titre de l'offre, accents et
  /// casse ignorés.
  final String recherche;
  final TriPromotions tri;

  /// Remise minimale en pour cent ; 0 n'écarte rien.
  final int remiseMin;

  /// Bornes du prix promotionnel, en FCFA. Nulles : pas de borne.
  final double? prixMin;
  final double? prixMax;

  final FinPromotions fin;

  const FiltresPromotions({
    this.recherche = '',
    this.tri = TriPromotions.finProche,
    this.remiseMin = 0,
    this.prixMin,
    this.prixMax,
    this.fin = FinPromotions.peuImporte,
  });

  /// Vrai dès qu'un réglage s'écarte de l'écran tel qu'il s'ouvre. Sert à
  /// n'afficher le compteur et « Tout effacer » que lorsqu'ils ont un sens.
  bool get actif =>
      recherche.trim().isNotEmpty ||
      tri != TriPromotions.finProche ||
      remiseMin > 0 ||
      prixMin != null ||
      prixMax != null ||
      fin != FinPromotions.peuImporte;

  /// Les réglages posés dans la feuille de filtres, la recherche exclue :
  /// c'est le nombre qui s'affiche en pastille sur le bouton.
  int get nombreDeReglages =>
      (tri != TriPromotions.finProche ? 1 : 0) +
      (remiseMin > 0 ? 1 : 0) +
      (prixMin != null || prixMax != null ? 1 : 0) +
      (fin != FinPromotions.peuImporte ? 1 : 0);

  /// Ce que la puce « Prix » affiche quand une borne est posée.
  String? get libellePrix {
    final min = prixMin, max = prixMax;
    if (min == null && max == null) return null;
    String montant(double v) => v.round().toString();
    if (min != null && max != null) return '${montant(min)} – ${montant(max)}';
    if (min != null) return 'Dès ${montant(min)}';
    return 'Jusqu’à ${montant(max!)}';
  }

  FiltresPromotions copyWith({
    String? recherche,
    TriPromotions? tri,
    int? remiseMin,
    Object? prixMin = _nonFourni,
    Object? prixMax = _nonFourni,
    FinPromotions? fin,
  }) {
    return FiltresPromotions(
      recherche: recherche ?? this.recherche,
      tri: tri ?? this.tri,
      remiseMin: remiseMin ?? this.remiseMin,
      prixMin: identical(prixMin, _nonFourni)
          ? this.prixMin
          : prixMin as double?,
      prixMax: identical(prixMax, _nonFourni)
          ? this.prixMax
          : prixMax as double?,
      fin: fin ?? this.fin,
    );
  }

  /// Les réglages de la feuille, remis à zéro ; la recherche en cours reste.
  FiltresPromotions get sansReglages => FiltresPromotions(recherche: recherche);
}

/// Les promotions à afficher : celles qui passent [filtres], dans l'ordre
/// demandé.
///
/// Une promotion déjà terminée n'y figure jamais, filtre ou pas — le serveur
/// peut en renvoyer une dont la fin vient de passer, et l'écran ne doit pas
/// l'annoncer comme un bon plan.
List<PromotionModel> appliquerFiltres(
  List<PromotionModel> promotions,
  FiltresPromotions filtres, {
  DateTime? maintenant,
}) {
  final now = maintenant ?? DateTime.now();
  final recherche = filtres.recherche.trim();
  final limiteFin = filtres.fin.delai == null
      ? null
      : now.add(filtres.fin.delai!);

  final retenues = promotions.where((p) {
    if (p.dateFin != null && !p.dateFin!.isAfter(now)) return false;

    if (recherche.isNotEmpty) {
      final nom = p.produitNom ?? '';
      if (!contientRecherche(nom, recherche) &&
          !contientRecherche(p.titre, recherche)) {
        return false;
      }
    }

    if (filtres.remiseMin > 0) {
      final remise = p.remise;
      // Sans prix normal connu, la remise est inconnue : on ne peut pas
      // affirmer qu'elle atteint le palier demandé.
      if (remise == null || remise < filtres.remiseMin) return false;
    }

    final min = filtres.prixMin, max = filtres.prixMax;
    if (min != null && p.prixPromo < min) return false;
    if (max != null && p.prixPromo > max) return false;

    if (limiteFin != null) {
      // Une promotion sans date de fin ne se termine pas « dans trois
      // jours » : elle n'a rien à faire dans une sélection par échéance.
      final fin = p.dateFin;
      if (fin == null || fin.isAfter(limiteFin)) return false;
    }

    return true;
  }).toList();

  retenues.sort((a, b) => _comparer(a, b, filtres.tri));
  return retenues;
}

int _comparer(PromotionModel a, PromotionModel b, TriPromotions tri) {
  switch (tri) {
    case TriPromotions.finProche:
      final fa = a.dateFin, fb = b.dateFin;
      // Sans date de fin, la promotion n'est jamais pressée : elle passe
      // derrière toutes celles qui le sont.
      if (fa == null) return fb == null ? 0 : 1;
      if (fb == null) return -1;
      return fa.compareTo(fb);
    case TriPromotions.remiseForte:
      final ra = a.remise, rb = b.remise;
      if (ra == null) return rb == null ? 0 : 1;
      if (rb == null) return -1;
      return rb.compareTo(ra);
    case TriPromotions.prixCroissant:
      return a.prixPromo.compareTo(b.prixPromo);
    case TriPromotions.prixDecroissant:
      return b.prixPromo.compareTo(a.prixPromo);
  }
}

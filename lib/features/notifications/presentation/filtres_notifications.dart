import '../../../core/utils/dates.dart';

/// Une période de l'écran Notifications.
///
/// Les quatre premières se calculent à partir du jour courant ; la dernière
/// attend deux dates choisies au calendrier.
enum PeriodeNotifications {
  toutes('Toute période'),
  aujourdhui('Aujourd’hui'),
  hier('Hier'),
  septJours('7 derniers jours'),
  trenteJours('30 derniers jours'),
  ceMois('Ce mois-ci'),
  personnalisee('Personnalisée');

  final String libelle;
  const PeriodeNotifications(this.libelle);
}

/// Ce qu'une notification annonce. La valeur est celle que le serveur range
/// dans la colonne `type` ; `null` ne filtre rien.
///
/// Les conversations n'y figurent pas : un message n'est pas enregistré en
/// notification, il part en push seul. Filtrer dessus ne rendrait jamais
/// rien.
enum TypeNotification {
  tous('Toutes', null),
  commande('Commandes', 'commande'),
  promotion('Promotions', 'promotion'),
  nouveauProduit('Nouveautés', 'nouveau_produit'),
  abonnement('Abonnement', 'abonnement'),
  panier('Panier', 'panier'),
  systeme('Système', 'systeme');

  final String libelle;
  final String? valeur;
  const TypeNotification(this.libelle, this.valeur);
}

const Object _nonFourni = Object();

/// Ce que l'écran Notifications demande au serveur.
///
/// Rien n'est filtré dans le téléphone : la liste arrive par pages de dix, et
/// filtrer la page affichée ne filtrerait que ces dix lignes — « cette
/// semaine » ne donnerait pas la même chose selon la page ouverte. Ces
/// réglages partent donc en paramètres d'URL (`du`, `au`, `type`, `nonLues`,
/// `q`), et c'est PostgreSQL qui tranche.
class FiltresNotifications {
  final PeriodeNotifications periode;

  /// Les deux bornes de [PeriodeNotifications.personnalisee], jour compris.
  /// Ignorées pour les autres périodes, qui se calculent seules.
  final DateTime? du;
  final DateTime? au;

  final TypeNotification type;
  final bool nonLues;

  /// Cherché dans le titre et dans le message, casse ignorée.
  final String recherche;

  const FiltresNotifications({
    this.periode = PeriodeNotifications.toutes,
    this.du,
    this.au,
    this.type = TypeNotification.tous,
    this.nonLues = false,
    this.recherche = '',
  });

  /// Les deux bornes effectives, pour [maintenant]. Nulles : pas de borne.
  ///
  /// La borne haute reste au jour courant plutôt qu'ouverte : une
  /// notification datée de demain — horloge décalée, tâche planifiée —
  /// n'appartient à aucune de ces périodes.
  ({DateTime? du, DateTime? au}) bornes([DateTime? maintenant]) {
    final m = maintenant ?? DateTime.now();
    final jour = DateTime(m.year, m.month, m.day);
    return switch (periode) {
      PeriodeNotifications.toutes => (du: null, au: null),
      PeriodeNotifications.aujourdhui => (du: jour, au: jour),
      PeriodeNotifications.hier => (
        du: jour.subtract(const Duration(days: 1)),
        au: jour.subtract(const Duration(days: 1)),
      ),
      // Sept jours comptés en incluant aujourd'hui : du lundi au dimanche
      // quand on est dimanche, et non huit jours.
      PeriodeNotifications.septJours => (
        du: jour.subtract(const Duration(days: 6)),
        au: jour,
      ),
      PeriodeNotifications.trenteJours => (
        du: jour.subtract(const Duration(days: 29)),
        au: jour,
      ),
      PeriodeNotifications.ceMois => (
        du: DateTime(m.year, m.month, 1),
        au: jour,
      ),
      PeriodeNotifications.personnalisee => (du: du, au: au),
    };
  }

  /// Les paramètres d'URL de `GET /notifications`. Un réglage au repos
  /// n'envoie rien : l'URL reste celle d'avant pour qui ne filtre pas.
  Map<String, dynamic> parametres([DateTime? maintenant]) {
    final b = bornes(maintenant);
    final q = recherche.trim();
    return {
      if (b.du != null) 'du': dateIso.format(b.du!),
      if (b.au != null) 'au': dateIso.format(b.au!),
      if (type.valeur != null) 'type': type.valeur,
      if (nonLues) 'nonLues': 'true',
      if (q.isNotEmpty) 'q': q,
    };
  }

  /// Vrai dès qu'un réglage s'écarte de l'écran tel qu'il s'ouvre. Sert à
  /// n'afficher « Tout effacer » que lorsqu'il a un sens.
  bool get actif =>
      periode != PeriodeNotifications.toutes ||
      type != TypeNotification.tous ||
      nonLues ||
      recherche.trim().isNotEmpty;

  /// Les réglages posés dans la feuille, la recherche exclue : le nombre
  /// qui s'affiche en pastille sur le bouton Filtrer.
  int get nombreDeReglages =>
      (periode != PeriodeNotifications.toutes ? 1 : 0) +
      (type != TypeNotification.tous ? 1 : 0) +
      (nonLues ? 1 : 0);

  /// Ce que la puce de période affiche quand elle est posée : la plage en
  /// clair pour une période personnalisée, son nom sinon.
  String? get libellePeriode {
    if (periode == PeriodeNotifications.toutes) return null;
    if (periode != PeriodeNotifications.personnalisee) return periode.libelle;
    final d = du, a = au;
    if (d == null && a == null) return null;
    String court(DateTime v) => '${v.day}/${v.month}';
    if (d != null && a != null) {
      return d == a ? court(d) : '${court(d)} – ${court(a)}';
    }
    return d != null ? 'Dès le ${court(d)}' : 'Jusqu’au ${court(a!)}';
  }

  /// Vrai quand « Personnalisée » est choisie sans aucune date : la feuille
  /// ne doit pas laisser valider un réglage qui ne filtre rien.
  bool get periodeIncomplete =>
      periode == PeriodeNotifications.personnalisee && du == null && au == null;

  FiltresNotifications copyWith({
    PeriodeNotifications? periode,
    Object? du = _nonFourni,
    Object? au = _nonFourni,
    TypeNotification? type,
    bool? nonLues,
    String? recherche,
  }) {
    return FiltresNotifications(
      periode: periode ?? this.periode,
      du: identical(du, _nonFourni) ? this.du : du as DateTime?,
      au: identical(au, _nonFourni) ? this.au : au as DateTime?,
      type: type ?? this.type,
      nonLues: nonLues ?? this.nonLues,
      recherche: recherche ?? this.recherche,
    );
  }

  /// Les réglages de la feuille, remis à zéro ; la recherche en cours reste.
  FiltresNotifications get sansReglages =>
      FiltresNotifications(recherche: recherche);

  /// Tout remis à zéro, recherche comprise : le « Tout effacer » de l'écran.
  FiltresNotifications get sansRien => const FiltresNotifications();

  @override
  bool operator ==(Object other) =>
      other is FiltresNotifications &&
      other.periode == periode &&
      other.du == du &&
      other.au == au &&
      other.type == type &&
      other.nonLues == nonLues &&
      other.recherche == recherche;

  @override
  int get hashCode => Object.hash(periode, du, au, type, nonLues, recherche);
}

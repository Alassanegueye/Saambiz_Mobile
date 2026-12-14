import '../../../core/utils/dates.dart';
import '../../notifications/presentation/filtres_notifications.dart'
    show FiltresNotifications, PeriodeNotifications;

/// La période d'une conversation, comptée sur son DERNIER message.
///
/// Les mêmes intitulés que l'écran Notifications, et la même règle de
/// calcul : les deux écrans se filtrent côte à côte, ils doivent entendre
/// « 7 derniers jours » de la même façon. C'est pour cela que ce fichier
/// réutilise [PeriodeNotifications] au lieu d'en déclarer un jumeau.
typedef PeriodeConversations = PeriodeNotifications;

/// À qui l'on parle.
///
/// Un vendeur se présente par sa boutique, une personne par son nom : c'est
/// la présence d'une boutique chez l'interlocuteur qui sépare les deux, et
/// c'est le serveur qui tranche.
enum AvecQui {
  tous('Tous', null),
  boutiques('Boutiques', 'boutique'),
  personnes('Clients', 'personne');

  final String libelle;
  final String? valeur;
  const AvecQui(this.libelle, this.valeur);
}

const Object _nonFourni = Object();

/// Ce que l'écran Messages demande au serveur.
///
/// Comme pour les notifications, rien n'est filtré dans le téléphone : la
/// liste arrive paginée, et filtrer la page reçue ne filtrerait que ces
/// lignes-là. Les réglages partent en paramètres d'URL — `du`, `au`,
/// `nonLues`, `avec`, `q`.
///
/// Le serveur les applique APRÈS avoir regroupé les messages par
/// interlocuteur : une conversation est le dernier message échangé avec
/// quelqu'un, et filtrer avant le regroupement changerait lequel est le
/// dernier.
class FiltresConversations {
  final PeriodeConversations periode;

  /// Les deux bornes de `personnalisee`, jour compris.
  final DateTime? du;
  final DateTime? au;

  final AvecQui avec;
  final bool nonLues;

  /// Cherché dans le nom de l'interlocuteur et dans le dernier message.
  final String recherche;

  const FiltresConversations({
    this.periode = PeriodeConversations.toutes,
    this.du,
    this.au,
    this.avec = AvecQui.tous,
    this.nonLues = false,
    this.recherche = '',
  });

  /// Les bornes effectives pour [maintenant]. Déléguées aux notifications :
  /// une seule règle, un seul endroit où elle peut se tromper.
  ({DateTime? du, DateTime? au}) bornes([DateTime? maintenant]) =>
      FiltresNotifications(periode: periode, du: du, au: au).bornes(maintenant);

  /// Les paramètres d'URL de `GET /messages/conversations`. Un réglage au
  /// repos n'envoie rien.
  Map<String, dynamic> parametres([DateTime? maintenant]) {
    final b = bornes(maintenant);
    final q = recherche.trim();
    return {
      if (b.du != null) 'du': dateIso.format(b.du!),
      if (b.au != null) 'au': dateIso.format(b.au!),
      if (avec.valeur != null) 'avec': avec.valeur,
      if (nonLues) 'nonLues': 'true',
      if (q.isNotEmpty) 'q': q,
    };
  }

  bool get actif =>
      periode != PeriodeConversations.toutes ||
      avec != AvecQui.tous ||
      nonLues ||
      recherche.trim().isNotEmpty;

  /// Les réglages de la feuille, la recherche exclue : la pastille.
  int get nombreDeReglages =>
      (periode != PeriodeConversations.toutes ? 1 : 0) +
      (avec != AvecQui.tous ? 1 : 0) +
      (nonLues ? 1 : 0);

  /// Ce que la puce de période affiche, ou `null` si aucune n'est posée.
  String? get libellePeriode =>
      FiltresNotifications(periode: periode, du: du, au: au).libellePeriode;

  /// « Personnalisée » sans aucune date : rien à valider.
  bool get periodeIncomplete =>
      periode == PeriodeConversations.personnalisee && du == null && au == null;

  FiltresConversations copyWith({
    PeriodeConversations? periode,
    Object? du = _nonFourni,
    Object? au = _nonFourni,
    AvecQui? avec,
    bool? nonLues,
    String? recherche,
  }) {
    return FiltresConversations(
      periode: periode ?? this.periode,
      du: identical(du, _nonFourni) ? this.du : du as DateTime?,
      au: identical(au, _nonFourni) ? this.au : au as DateTime?,
      avec: avec ?? this.avec,
      nonLues: nonLues ?? this.nonLues,
      recherche: recherche ?? this.recherche,
    );
  }

  /// Les réglages de la feuille remis à zéro ; la recherche en cours reste.
  FiltresConversations get sansReglages =>
      FiltresConversations(recherche: recherche);

  /// Tout remis à zéro, recherche comprise.
  FiltresConversations get sansRien => const FiltresConversations();

  @override
  bool operator ==(Object other) =>
      other is FiltresConversations &&
      other.periode == periode &&
      other.du == du &&
      other.au == au &&
      other.avec == avec &&
      other.nonLues == nonLues &&
      other.recherche == recherche;

  @override
  int get hashCode => Object.hash(periode, du, au, avec, nonLues, recherche);
}

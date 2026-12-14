/// L'intitulé d'un jour dans une liste groupée : « Aujourd'hui · 14 déc. »,
/// « Hier · 13 déc. », « Mercredi 10 déc. ».
///
/// Écrit à la main, et non par `DateFormat('EEEE')` : les données de la
/// locale française ne sont pas chargées dans l'application, et `intl`
/// rendrait « Wednesday » sans prévenir.

const joursFr = [
  'Lundi',
  'Mardi',
  'Mercredi',
  'Jeudi',
  'Vendredi',
  'Samedi',
  'Dimanche',
];

const moisFr = [
  'janv.',
  'févr.',
  'mars',
  'avr.',
  'mai',
  'juin',
  'juil.',
  'août',
  'sept.',
  'oct.',
  'nov.',
  'déc.',
];

/// Le jour de [date], lu depuis [maintenant].
///
/// L'année n'est écrite que lorsqu'elle diffère de l'année en cours : la
/// porter partout alourdit une liste où presque tout date de cette semaine.
String libelleJour(DateTime date, {DateTime? maintenant}) {
  final m = maintenant ?? DateTime.now();
  final d = date.toLocal();
  final jour = DateTime(d.year, d.month, d.day);
  final ecart = DateTime(m.year, m.month, m.day).difference(jour).inDays;
  final quantieme = '${d.day} ${moisFr[d.month - 1]}';
  final annee = d.year == m.year ? '' : ' ${d.year}';
  // Un écart négatif est une date à venir : elle se lit « aujourd'hui »
  // plutôt que « dans 2 jours », qui n'a pas de sens dans un historique.
  if (ecart <= 0) return 'Aujourd’hui · $quantieme$annee';
  if (ecart == 1) return 'Hier · $quantieme$annee';
  return '${joursFr[jour.weekday - 1]} $quantieme$annee';
}

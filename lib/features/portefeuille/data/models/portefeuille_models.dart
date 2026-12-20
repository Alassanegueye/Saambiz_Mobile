/// Modèles du portefeuille vendeur.
library;

/// Le portefeuille du vendeur, tel que le serveur le rend.
///
/// ## Pourquoi tout est lu avec tolérance
///
/// Les montants viennent de colonnes `DECIMAL` : Sequelize les sérialise
/// parfois en nombre, parfois en chaîne (« 27000.00 »), selon le pilote et le
/// chemin de lecture. Un `as double` planterait l'écran du vendeur sur sa
/// propre page d'argent — l'endroit où une panne est la moins acceptable.

/// « 27000.00 », 27000, 27000.0 → 27000.0 ; n'importe quoi d'autre → 0.
double montantDepuisJson(dynamic brut) {
  if (brut is num) return brut.toDouble();
  return double.tryParse('$brut') ?? 0;
}

DateTime? _dateDepuisJson(dynamic brut) {
  if (brut == null) return null;
  return DateTime.tryParse('$brut')?.toLocal();
}

/// Un virement déjà demandé, résumé, tel qu'il apparaît dans le résumé.
class VersementEnCours {
  final String id;
  final double montant;
  final String methode;
  final DateTime? demandeeLe;

  const VersementEnCours({
    required this.id,
    required this.montant,
    required this.methode,
    this.demandeeLe,
  });

  factory VersementEnCours.fromJson(Map<String, dynamic> json) =>
      VersementEnCours(
        id: (json['id'] ?? '').toString(),
        montant: montantDepuisJson(json['montant']),
        methode: (json['methode'] ?? '').toString(),
        demandeeLe: _dateDepuisJson(json['demandeeLe']),
      );
}

/// Ce que la plateforme doit au vendeur, et dans quel état.
///
/// [disponible] et [enAttente] ne sont pas la même chose, et l'écran ne doit
/// jamais les additionner : le premier est versable aujourd'hui, le second est
/// encaissé mais pas encore livré, donc encore annulable. Les mélanger ferait
/// réclamer un montant que le serveur refuserait.
class ResumePortefeuille {
  final double disponible;
  final double enAttente;
  final double totalVerse;
  final double montantMinimum;
  final bool versementPossible;
  final VersementEnCours? versementEnCours;

  const ResumePortefeuille({
    this.disponible = 0,
    this.enAttente = 0,
    this.totalVerse = 0,
    this.montantMinimum = 1000,
    this.versementPossible = false,
    this.versementEnCours,
  });

  factory ResumePortefeuille.fromJson(Map<String, dynamic> json) {
    final enCours = json['versementEnCours'];
    return ResumePortefeuille(
      disponible: montantDepuisJson(json['disponible']),
      enAttente: montantDepuisJson(json['enAttente']),
      totalVerse: montantDepuisJson(json['totalVerse']),
      montantMinimum: montantDepuisJson(json['montantMinimum']),
      versementPossible: json['versementPossible'] == true,
      versementEnCours: enCours is Map
          ? VersementEnCours.fromJson(Map<String, dynamic>.from(enCours))
          : null,
    );
  }
}

/// Une ligne du grand livre : une vente encaissée, un virement, une
/// restitution.
class MouvementPortefeuille {
  final String id;
  final String type;
  final double montant;
  final double soldeApres;
  final String libelle;
  final DateTime? date;

  const MouvementPortefeuille({
    required this.id,
    required this.type,
    required this.montant,
    required this.soldeApres,
    required this.libelle,
    this.date,
  });

  /// Un crédit se lit « + », un débit « − ». Le signe vient du montant, pas
  /// du type : c'est le serveur qui décide du sens, et l'écran le suit.
  bool get estCredit => montant >= 0;

  factory MouvementPortefeuille.fromJson(Map<String, dynamic> json) =>
      MouvementPortefeuille(
        id: (json['id'] ?? '').toString(),
        type: (json['type'] ?? '').toString(),
        montant: montantDepuisJson(json['montant']),
        soldeApres: montantDepuisJson(json['soldeApres']),
        libelle: (json['libelle'] ?? '').toString(),
        date: _dateDepuisJson(json['date']),
      );
}

/// Une demande de versement et ce qu'elle est devenue.
class Versement {
  final String id;
  final double montant;
  final String methode;
  final String numero;
  final String statut;
  final String? reference;
  final String? motifRejet;
  final DateTime? demandeeLe;
  final DateTime? traiteeLe;

  const Versement({
    required this.id,
    required this.montant,
    required this.methode,
    required this.numero,
    required this.statut,
    this.reference,
    this.motifRejet,
    this.demandeeLe,
    this.traiteeLe,
  });

  bool get enAttente => statut == 'demande';
  bool get payee => statut == 'payee';
  bool get rejetee => statut == 'rejetee';

  String get libelleMethode => methode == 'wave' ? 'Wave' : 'Orange Money';

  factory Versement.fromJson(Map<String, dynamic> json) {
    final motif = (json['motifRejet'] ?? '').toString().trim();
    final reference = (json['reference'] ?? '').toString().trim();
    return Versement(
      id: (json['id'] ?? '').toString(),
      montant: montantDepuisJson(json['montant']),
      methode: (json['methode'] ?? '').toString(),
      numero: (json['numero'] ?? '').toString(),
      statut: (json['statut'] ?? 'demande').toString(),
      reference: reference.isEmpty ? null : reference,
      motifRejet: motif.isEmpty ? null : motif,
      demandeeLe: _dateDepuisJson(json['demandeeLe']),
      traiteeLe: _dateDepuisJson(json['traiteeLe']),
    );
  }
}

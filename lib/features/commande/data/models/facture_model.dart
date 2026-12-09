/// La pièce comptable d'une commande payée, telle que le serveur la décrit.
///
/// L'application ne reçoit JAMAIS les octets du PDF : le serveur rend un lien
/// signé de courte durée vers le stockage privé. C'est voulu — faire transiter
/// le fichier par l'API coûterait une requête lourde à chaque consultation,
/// et une adresse permanente se recopierait hors de l'application, alors que
/// le document porte le nom, le téléphone et l'adresse du client.
///
/// [url] peut donc être nul : la facture existe, son fichier n'est pas encore
/// disponible (rendu en cours, ou stockage non configuré). L'écran doit le
/// dire au lieu d'ouvrir un lien vide.
class FactureModel {
  /// « FAC-CHEZ-AWA-2026-0042 » ou « REC-… » pour un reçu.
  final String numero;

  /// 'facture' quand la boutique a un NINEA, 'recu' sinon.
  final String type;

  final DateTime? emiseLe;
  final num montantTotal;
  final String devise;

  /// Lien signé vers le PDF. Nul si le fichier n'est pas prêt.
  final String? url;

  /// Durée de validité du lien, en secondes. Sert à redemander un lien frais
  /// plutôt qu'à réutiliser celui-ci après coup.
  final int? expireDansSecondes;

  const FactureModel({
    required this.numero,
    required this.type,
    required this.emiseLe,
    required this.montantTotal,
    required this.devise,
    required this.url,
    required this.expireDansSecondes,
  });

  bool get estFacture => type == 'facture';

  /// Ce qu'on écrit sur le bouton et dans l'entête : une boutique sans NINEA
  /// émet un reçu, pas une facture, et l'application ne doit pas prétendre le
  /// contraire.
  String get libelle => estFacture ? 'Facture' : 'Reçu';

  factory FactureModel.fromJson(Map<String, dynamic> json) {
    final brut = json['emiseLe'];
    return FactureModel(
      numero: (json['numero'] ?? '').toString(),
      type: (json['type'] ?? 'recu').toString(),
      emiseLe: brut == null ? null : DateTime.tryParse(brut.toString()),
      montantTotal: json['montantTotal'] is num
          ? json['montantTotal'] as num
          : num.tryParse('${json['montantTotal']}') ?? 0,
      devise: (json['devise'] ?? 'XOF').toString(),
      url: (json['url'] as String?)?.trim().isEmpty ?? true
          ? null
          : json['url'] as String,
      expireDansSecondes: json['expireDansSecondes'] is num
          ? (json['expireDansSecondes'] as num).toInt()
          : null,
    );
  }
}

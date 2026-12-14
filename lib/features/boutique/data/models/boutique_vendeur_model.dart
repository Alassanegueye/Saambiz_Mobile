import '../../domain/entities/boutique.dart';

class BoutiqueVendeurModel extends Boutique {
  const BoutiqueVendeurModel({
    required super.id,
    required super.nom,
    required super.description,
    required super.localisation,
    super.telephone,
    super.logo,
    super.enPause,
    super.latitude,
    super.longitude,
    super.categories,
  });

  /// Postgres rend ses DECIMAL sous forme de chaînes : « 14.69280000 ».
  static double? _nombre(dynamic valeur) =>
      valeur == null ? null : double.tryParse(valeur.toString());

  factory BoutiqueVendeurModel.fromJson(Map<String, dynamic> json) {
    final data = (json['boutique'] ?? json) as Map<String, dynamic>;
    final statut = data['statut']?.toString();
    return BoutiqueVendeurModel(
      id: data['id']?.toString() ?? '',
      nom: data['nom']?.toString() ?? '',
      description: data['description']?.toString() ?? '',
      localisation: data['localisation']?.toString() ?? '',
      telephone: data['telephone']?.toString(),
      logo: data['logo']?.toString(),
      enPause: statut == 'pause' || data['enPause'] == true,
      latitude: _nombre(data['latitude']),
      longitude: _nombre(data['longitude']),
      categories: (data['categories'] as List? ?? [])
          .map(
            (c) => c is Map
                ? (c['slug'] ?? c['nom'] ?? c['id'])?.toString()
                : c?.toString(),
          )
          .whereType<String>()
          .where((c) => c.isNotEmpty)
          .toList(),
    );
  }
}

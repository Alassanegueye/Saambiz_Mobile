// Article du panier (stocké localement sur l'appareil)

import '../../../categories/data/nuancier.dart';

class PanierItem {
  final String produitId;
  final String nom;
  final double prix;
  final String image;
  final String vendeurId;
  final String vendeurNom;

  /// Options choisies par le client : { 'Tailles': 'XL', 'Parfums': 'Bissap' }.
  final Map<String, String> options;
  int quantite;

  PanierItem({
    required this.produitId,
    required this.nom,
    required this.prix,
    required this.image,
    required this.vendeurId,
    required this.vendeurNom,
    this.options = const {},
    this.quantite = 1,
  });

  double get sousTotal => prix * quantite;

  /// Identifie une ligne : le produit ET les options choisies. Deux tailles
  /// d'un même habit font deux lignes.
  String get cle {
    if (options.isEmpty) return produitId;
    final cles = options.keys.toList()..sort();
    return '$produitId|${cles.map((k) => '$k=${options[k]}').join('&')}';
  }

  /// « Tailles : XL · Parfums : Bissap »
  String get libelleOptions =>
      options.entries.map((e) => '${e.key} : ${e.value}').join(', ');

  /// La teinte de la couleur choisie, quand elle est reconnaissable.
  ///
  /// Le panier ne conserve qu'un TEXTE, et c'est voulu : le nom est ce qui
  /// fait foi entre l'acheteur et le vendeur, et il doit tenir même si le
  /// nuancier change. La pastille n'est qu'un rappel visuel, retrouvée à
  /// partir du nom — elle manque pour une couleur que le vendeur a nommée
  /// lui-même, et rien n'est faussé pour autant.
  String? get teinteChoisie {
    for (final e in options.entries) {
      if (_sansAccents(e.key).contains('couleur')) {
        final code = codeDuNom(e.value);
        if (code != null) return code;
      }
    }
    return null;
  }

  static String _sansAccents(String s) => s.toLowerCase().trim();

  Map<String, dynamic> toJson() => {
    'produitId': produitId,
    'nom': nom,
    'prix': prix,
    'image': image,
    'vendeurId': vendeurId,
    'vendeurNom': vendeurNom,
    if (options.isNotEmpty) 'options': options,
    'quantite': quantite,
  };

  factory PanierItem.fromJson(Map<String, dynamic> json) => PanierItem(
    produitId: json['produitId']?.toString() ?? '',
    nom: json['nom'] ?? '',
    prix: (json['prix'] is num)
        ? (json['prix'] as num).toDouble()
        : double.tryParse('${json['prix']}') ?? 0,
    image: json['image'] ?? '',
    vendeurId: json['vendeurId']?.toString() ?? '',
    vendeurNom: json['vendeurNom'] ?? '',
    options: json['options'] is Map
        ? (json['options'] as Map).map(
            (k, v) => MapEntry(k.toString(), v.toString()),
          )
        : const {},
    quantite: (json['quantite'] is int)
        ? json['quantite']
        : int.tryParse('${json['quantite']}') ?? 1,
  );
}

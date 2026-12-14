import 'package:equatable/equatable.dart';

/// Boutique du vendeur connecté (GET/POST/PUT /vendeur/*-boutique).
class Boutique extends Equatable {
  final String id;
  final String nom;
  final String description;
  final String localisation;
  final String? telephone;
  final String? logo;
  final bool enPause;

  /// Position relevée au GPS par le vendeur, depuis sa boutique.
  ///
  /// `localisation` est une ville écrite à la main, bonne à lire ; ces
  /// coordonnées-ci sont ce qui fait entrer la boutique dans « Près de chez
  /// vous » et les classements par distance. Nulles tant que le vendeur ne
  /// les a pas enregistrées.
  final double? latitude;
  final double? longitude;

  /// Slugs des catégories (1 à 3), la principale en premier.
  final List<String> categories;

  const Boutique({
    required this.id,
    required this.nom,
    required this.description,
    required this.localisation,
    this.telephone,
    this.logo,
    this.enPause = false,
    this.latitude,
    this.longitude,
    this.categories = const [],
  });

  /// Vrai si la boutique est plaçable sur une carte.
  bool get aUnePosition => latitude != null && longitude != null;

  @override
  List<Object?> get props => [
    id,
    nom,
    description,
    localisation,
    telephone,
    logo,
    enPause,
    latitude,
    longitude,
    categories,
  ];
}

import 'package:equatable/equatable.dart';

abstract class BoutiqueEvent extends Equatable {
  @override
  List<Object?> get props => [];
}

class LoadMaBoutique extends BoutiqueEvent {}

class CreerBoutiqueRequested extends BoutiqueEvent {
  final String nom;
  final String description;
  final String localisation;
  final String telephone;
  final String? categorie;
  final List<String>? categories;
  final String? slogan;
  final String? logoPath;

  /// Position de la boutique, relevée au GPS par le vendeur.
  final double? latitude;
  final double? longitude;

  CreerBoutiqueRequested({
    required this.nom,
    required this.description,
    required this.localisation,
    required this.telephone,
    this.categorie,
    this.categories,
    this.slogan,
    this.logoPath,
    this.latitude,
    this.longitude,
  });

  @override
  List<Object?> get props => [
    nom,
    description,
    localisation,
    telephone,
    categorie,
    categories,
    slogan,
    logoPath,
    latitude,
    longitude,
  ];
}

class ModifierBoutiqueRequested extends BoutiqueEvent {
  final String? nom;
  final String? description;
  final String? localisation;
  final String? telephone;
  final String? categorie;
  final List<String>? categories;
  final String? slogan;
  final String? logoPath;

  /// Position de la boutique, relevée au GPS par le vendeur.
  final double? latitude;
  final double? longitude;

  ModifierBoutiqueRequested({
    this.nom,
    this.description,
    this.localisation,
    this.telephone,
    this.categorie,
    this.categories,
    this.slogan,
    this.logoPath,
    this.latitude,
    this.longitude,
  });

  @override
  List<Object?> get props => [
    nom,
    description,
    localisation,
    telephone,
    categorie,
    categories,
    slogan,
    logoPath,
    latitude,
    longitude,
  ];
}

class PauseBoutiqueRequested extends BoutiqueEvent {}

class ReactiverBoutiqueRequested extends BoutiqueEvent {}

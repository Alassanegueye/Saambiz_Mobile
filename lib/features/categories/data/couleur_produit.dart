import 'dart:ui' show Color;

import 'nuancier.dart';

/// Une couleur de produit : une teinte, un nom.
///
/// Le format est celui que l'API attend et rend
/// (`Saambiz_Back/src/services/categories/specifications.js`) :
/// `[{ code: '#e67e22', nom: 'Terracotta' }]`.
///
/// [code] peut manquer. Un produit saisi avant le nuancier porte un nom sans
/// teinte — « blanc orange bleu », tapé d'une traite dans l'ancien champ
/// texte. Le serveur le conserve plutôt que de le perdre, et le vendeur n'a
/// plus qu'à choisir la couleur quand il repasse sur sa fiche. Une couleur
/// sans code s'affiche donc en toutes lettres, sans pastille : en inventer
/// une montrerait une teinte que personne n'a choisie.
class CouleurProduit {
  final String? code;
  final String nom;

  const CouleurProduit({this.code, required this.nom});

  /// La teinte à peindre, ou `null` quand il n'y en a pas de sûre.
  Color? get couleur => couleurDeCode(code);

  factory CouleurProduit.fromJson(Map<String, dynamic> j) {
    final code = j['code']?.toString().trim().toLowerCase();
    final valide = couleurDeCode(code) != null ? code : null;
    return CouleurProduit(code: valide, nom: j['nom']?.toString().trim() ?? '');
  }

  Map<String, dynamic> toJson() => {if (code != null) 'code': code, 'nom': nom};

  /// Lit une valeur d'attribut, quelle que soit la forme reçue.
  ///
  /// Trois formes coexistent en base, et toutes doivent se lire :
  ///   - les objets du nuancier, `[{code, nom}]` ;
  ///   - un nom seul, `['Noir']`, hérité de l'ancien champ texte ;
  ///   - une chaîne unique, `'Noir, Blanc'`, d'un produit plus ancien encore.
  ///
  /// Une valeur sans nom lisible est écartée : une pastille anonyme ne se
  /// choisit pas, et ne partirait nulle part dans la commande.
  static List<CouleurProduit> liste(dynamic brut) {
    final Iterable<dynamic> entrees = brut is List
        ? brut
        : (brut is String && brut.trim().isNotEmpty
              ? brut.split(',').map((e) => e.trim())
              : const <dynamic>[]);
    final couleurs = <CouleurProduit>[];
    for (final e in entrees) {
      if (e is Map) {
        final c = CouleurProduit.fromJson(Map<String, dynamic>.from(e));
        if (c.nom.isNotEmpty) couleurs.add(c);
      } else {
        final nom = e.toString().trim();
        if (nom.isNotEmpty) couleurs.add(CouleurProduit(nom: nom));
      }
    }
    return couleurs;
  }

  /// Deux fois la même teinte ne sert à rien ; à défaut de code, le nom fait
  /// foi. Même règle que le serveur, pour que l'écran et la base s'accordent.
  static bool dejaChoisie(List<CouleurProduit> liste, CouleurProduit c) {
    final empreinte = (c.code ?? c.nom).toLowerCase();
    return liste.any((x) => (x.code ?? x.nom).toLowerCase() == empreinte);
  }

  @override
  bool operator ==(Object other) =>
      other is CouleurProduit && other.code == code && other.nom == nom;

  @override
  int get hashCode => Object.hash(code, nom);

  @override
  String toString() => nom;
}

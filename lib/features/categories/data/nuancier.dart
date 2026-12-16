import 'dart:ui' show Color;

/// Le nuancier des couleurs de produits : les teintes proposées au vendeur.
///
/// ── CE NUANCIER N'EST PAS LE THÈME ──
///
/// Rien ici ne doit servir à peindre une interface. Ce sont des données
/// commerciales : la teinte d'un boubou, pas celle d'un bouton. Les couleurs
/// de l'application vivent dans `core/theme/app_color.dart`, et les deux ne
/// se croisent jamais.
///
/// ── RECOPIÉ DU SERVEUR, PAS TÉLÉCHARGÉ ──
///
/// `Saambiz_Back/src/utils/nuancier.js` tient la même liste, dans le même
/// ordre. Recopiée pour que le formulaire produit marche même quand la
/// configuration n'a pas pu être chargée — comme la liste des devises.
///
/// LES DEUX FICHIERS SE MODIFIENT ENSEMBLE. Une teinte ajoutée là-bas et
/// oubliée ici ne se voit pas : le vendeur sur téléphone ne la verra
/// simplement jamais, sans le moindre message d'erreur.
///
/// Le serveur, lui, accepte n'importe quel `#rrggbb` : cette liste propose,
/// elle ne restreint pas. « Autre couleur » ouvre un choix libre.

/// Une teinte du nuancier : un code, un nom.
class Teinte {
  final String code;
  final String nom;
  const Teinte(this.code, this.nom);

  Color get couleur => couleurDeCode(code)!;
}

const nuancier = <Teinte>[
  Teinte('#000000', 'Noir'),
  Teinte('#ffffff', 'Blanc'),
  Teinte('#aaa9ad', 'Argenté'),
  Teinte('#808080', 'Gris'),
  Teinte('#c0392b', 'Rouge'),
  Teinte('#7f1d1d', 'Bordeaux'),
  Teinte('#e67e22', 'Orange'),
  Teinte('#ff7f50', 'Corail'),
  Teinte('#f1c40f', 'Jaune'),
  Teinte('#f2b705', 'Ocre'),
  Teinte('#b8860b', 'Doré'),
  Teinte('#27ae60', 'Vert'),
  Teinte('#145a32', 'Vert foncé'),
  Teinte('#8a7f4a', 'Kaki'),
  Teinte('#14b8a6', 'Turquoise'),
  Teinte('#2980b9', 'Bleu'),
  Teinte('#7dd3fc', 'Bleu ciel'),
  Teinte('#0d1b3d', 'Bleu nuit'),
  Teinte('#8e44ad', 'Violet'),
  Teinte('#5b2a4e', 'Prune'),
  Teinte('#ff9ff3', 'Rose'),
  Teinte('#795548', 'Marron'),
  Teinte('#c19a6b', 'Camel'),
  Teinte('#d2b48c', 'Beige'),
  Teinte('#f5f0e1', 'Écru'),
];

/// `#e67e22` en [Color], ou `null` si ce n'est pas un code lisible.
///
/// Une valeur illisible ne donne PAS une couleur de repli : une pastille
/// grise inventée ferait croire à une teinte que le vendeur n'a pas choisie.
/// L'appelant affiche alors le nom seul.
Color? couleurDeCode(String? code) {
  final c = (code ?? '').trim().toLowerCase();
  if (!RegExp(r'^#[0-9a-f]{6}$').hasMatch(c)) return null;
  return Color(0xFF000000 | int.parse(c.substring(1), radix: 16));
}

/// Le nom que porte un code du nuancier, ou `null`.
///
/// Propose un nom au vendeur qui vient de choisir une teinte ; ce qu'il écrit
/// ensuite fait foi.
String? nomDuCode(String? code) {
  final c = (code ?? '').trim().toLowerCase();
  for (final t in nuancier) {
    if (t.code == c) return t.nom;
  }
  return null;
}

/// Le nom de la teinte du nuancier la plus proche de [code].
///
/// Distance euclidienne dans RVB : grossière pour l'œil, largement suffisante
/// pour une suggestion que le vendeur relit. Sans elle, il devrait nommer
/// lui-même chaque couleur libre, et on retrouverait les « rouge », « Rouge
/// vif » et « bordeaux » que ce champ vient corriger.
String nomSuggere(String code) {
  final couleur = couleurDeCode(code);
  if (couleur == null) return '';
  var meilleur = nuancier.first;
  var distance = double.infinity;
  for (final t in nuancier) {
    final c = t.couleur;
    final d =
        ((couleur.r - c.r) * (couleur.r - c.r) +
                (couleur.g - c.g) * (couleur.g - c.g) +
                (couleur.b - c.b) * (couleur.b - c.b))
            .toDouble();
    if (d < distance) {
      distance = d;
      meilleur = t;
    }
  }
  return meilleur.nom;
}

/// Le code de la teinte qui porte ce nom dans le nuancier, ou `null`.
///
/// L'inverse de [nomDuCode], pour les écrans qui n'ont que le nom sous la
/// main : le panier et la commande ne conservent qu'un TEXTE, et c'est voulu
/// — c'est lui qui fait foi entre l'acheteur et le vendeur. Un nom du
/// nuancier retrouve donc sa pastille, un nom inventé par le vendeur reste
/// écrit en toutes lettres. Les accents et la casse sont ignorés, « ECRU »
/// et « Écru » désignant la même étoffe.
String? codeDuNom(String? nom) {
  final cherche = _sansAccents(nom ?? '');
  if (cherche.isEmpty) return null;
  for (final t in nuancier) {
    if (_sansAccents(t.nom) == cherche) return t.code;
  }
  return null;
}

const _accents = {
  'à': 'a',
  'â': 'a',
  'ä': 'a',
  'á': 'a',
  'é': 'e',
  'è': 'e',
  'ê': 'e',
  'ë': 'e',
  'î': 'i',
  'ï': 'i',
  'í': 'i',
  'ô': 'o',
  'ö': 'o',
  'ó': 'o',
  'ù': 'u',
  'û': 'u',
  'ü': 'u',
  'ú': 'u',
  'ç': 'c',
  'ñ': 'n',
};

String _sansAccents(String s) {
  final b = StringBuffer();
  for (final c in s.toLowerCase().trim().split('')) {
    b.write(_accents[c] ?? c);
  }
  return b.toString();
}

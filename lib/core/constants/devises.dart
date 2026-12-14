import 'package:intl/intl.dart';

/// Un prix d'affichage dans une autre devise que le franc CFA.
///
/// ── CE QUE CE PRIX N'EST PAS ──
///
/// Il ne sert jamais à payer. Le franc CFA reste la seule devise de la
/// transaction : le panier, la commande et le paiement lisent le prix en
/// francs, et rien d'autre. Un prix en euros est une indication pour un
/// client de la diaspora, affichée à côté — pas un moyen de régler.
///
/// Le vendeur saisit chaque montant à la main. Aucune conversion
/// automatique : un taux de change ferait bouger ses prix tout seul, d'un
/// jour à l'autre, sans qu'il l'ait décidé.
class PrixDevise {
  /// Code ISO 4217 : « EUR », « USD »…
  final String devise;
  final double prix;

  /// Symbole d'affichage, envoyé par le serveur ; à défaut, [kDevises] le
  /// retrouve, et en dernier recours c'est le code qui s'affiche.
  final String symbole;

  const PrixDevise({
    required this.devise,
    required this.prix,
    required this.symbole,
  });

  factory PrixDevise.fromJson(Map<String, dynamic> j) {
    final code = (j['devise'] ?? '').toString().toUpperCase();
    final brut = j['prix'];
    return PrixDevise(
      devise: code,
      prix: brut is num
          ? brut.toDouble()
          : double.tryParse('${brut ?? ''}') ?? 0,
      symbole: (j['symbole'] ?? kDevises[code]?.symbole ?? code).toString(),
    );
  }

  Map<String, dynamic> versJson() => {'devise': devise, 'prix': prix};

  /// Ce qui se lit à l'écran : « 12,50 € », « 15 $ ».
  ///
  /// Les décimales ne s'affichent que si elles existent — un prix rond ne
  /// gagne rien à traîner « ,00 ».
  String get affichage {
    final entier = prix == prix.roundToDouble();
    final nombre = NumberFormat(entier ? '#,##0' : '#,##0.00', 'fr_FR')
        .format(prix)
        .replaceAll(' ', ' ');
    return '$nombre $symbole';
  }

  /// Lisible et vérifiable : un code connu, un montant positif.
  bool get valide => prix > 0 && kDevises.containsKey(devise);
}

/// Une devise proposée au vendeur.
class Devise {
  final String code;
  final String nom;
  final String symbole;
  const Devise(this.code, this.nom, this.symbole);
}

/// Les devises que le vendeur peut choisir.
///
/// Copie de `src/utils/devises.js` côté serveur, qui reste seul juge à
/// l'écriture : une devise absente là-bas est refusée, quoi qu'en dise cette
/// liste. Elle est recopiée ici plutôt que téléchargée pour que le
/// formulaire produit fonctionne même quand la configuration n'a pas pu être
/// chargée — des codes ISO et des symboles ne bougent pas d'un mois à
/// l'autre. **Toute modification va dans les deux fichiers.**
///
/// XOF n'y est pas : c'est le franc CFA, déjà saisi dans le champ « Prix ».
const Map<String, Devise> kDevises = {
  'EUR': Devise('EUR', 'Euro', '€'),
  'USD': Devise('USD', 'Dollar américain', '\$'),
  'GBP': Devise('GBP', 'Livre sterling', '£'),
  'CAD': Devise('CAD', 'Dollar canadien', 'CA\$'),
  'CHF': Devise('CHF', 'Franc suisse', 'CHF'),
  'AED': Devise('AED', 'Dirham des Émirats', 'AED'),
  'SAR': Devise('SAR', 'Riyal saoudien', 'SAR'),
  'MAD': Devise('MAD', 'Dirham marocain', 'MAD'),
  'XAF': Devise('XAF', 'Franc CFA (Afrique centrale)', 'FCFA'),
  'NGN': Devise('NGN', 'Naira', '₦'),
  'GHS': Devise('GHS', 'Cedi ghanéen', 'GH₵'),
  'GMD': Devise('GMD', 'Dalasi gambien', 'D'),
  'MRU': Devise('MRU', 'Ouguiya mauritanien', 'UM'),
  'CNY': Devise('CNY', 'Yuan', '¥'),
  'TRY': Devise('TRY', 'Livre turque', '₺'),
};

/// Autant de prix en devises qu'un produit peut porter. Même plafond que le
/// serveur (`MAX_PRIX_DEVISES`), pour refuser le septième avant l'envoi
/// plutôt qu'après.
const int kMaxPrixDevises = 6;

/// Lit la liste renvoyée par le serveur (`prixDevises`), en écartant ce qui
/// ne s'afficherait pas proprement.
List<PrixDevise> lirePrixDevises(dynamic brut) {
  if (brut is! List) return const [];
  return brut
      .whereType<Map>()
      .map((e) => PrixDevise.fromJson(Map<String, dynamic>.from(e)))
      .where((p) => p.prix > 0 && p.devise.isNotEmpty)
      .toList();
}

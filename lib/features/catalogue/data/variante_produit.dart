/// STOCK PAR DÉCLINAISON — le miroir de `utils/variantes.js` côté serveur.
///
/// Un boubou décliné en S/M/L/XL et quatre couleurs n'a pas un stock, il en a
/// seize. Jusqu'ici la fiche annonçait « 10 en stock » sans dire lesquels :
/// le client prenait le XL rouge qu'il n'y avait plus, payait, et la commande
/// finissait annulée.
///
/// ── POURQUOI CETTE LOGIQUE EXISTE DES DEUX CÔTÉS ──
///
/// Le serveur refuse de toute façon une vente au-delà du stock d'une
/// déclinaison : c'est lui qui fait foi, et cette règle-ci ne la remplace pas.
/// Mais un refus au paiement arrive trop tard — le client a déjà choisi sa
/// livraison et saisi son adresse. La fiche doit donc pouvoir dire « plus de
/// XL » AVANT, et pour cela elle doit savoir rapprocher un choix d'une
/// déclinaison exactement comme le serveur le fait.
///
/// Les deux règles doivent donc rester identiques : valeurs normalisées
/// (minuscules, sans accents), correspondance par sous-ensemble, la
/// déclinaison la plus précise l'emporte. Si l'une change, l'autre aussi.
library;

/// Le stock d'une déclinaison précise : « M / Écru : 4 ».
class VarianteProduit {
  final String id;

  /// `{ 'tailles': 'M', 'couleurs': 'Écru' }` — la clé de la spécification et
  /// la valeur, telle que le client la lit.
  final Map<String, String> combinaison;

  final int quantite;

  const VarianteProduit({
    required this.id,
    required this.combinaison,
    required this.quantite,
  });

  bool get enRupture => quantite <= 0;

  /// « M / Écru » — de quoi nommer la déclinaison dans une phrase.
  String get libelle => combinaison.values
      .map((v) => v.trim())
      .where((v) => v.isNotEmpty)
      .join(' / ');

  factory VarianteProduit.fromJson(Map<String, dynamic> j) {
    final brute = j['combinaison'];
    final combinaison = <String, String>{};
    if (brute is Map) {
      brute.forEach((cle, valeur) {
        final texte = valeur is Map
            ? (valeur['nom'] ?? valeur['code'] ?? '').toString()
            : (valeur ?? '').toString();
        if (texte.trim().isNotEmpty) combinaison['$cle'] = texte.trim();
      });
    }
    return VarianteProduit(
      id: j['id']?.toString() ?? '',
      combinaison: combinaison,
      quantite: (j['quantite'] is num) ? (j['quantite'] as num).toInt() : 0,
    );
  }

  static List<VarianteProduit> liste(dynamic brut) {
    if (brut is! List) return const [];
    return brut
        .whereType<Map>()
        .map((e) => VarianteProduit.fromJson(Map<String, dynamic>.from(e)))
        .where((v) => v.combinaison.isNotEmpty)
        .toList();
  }
}

const Map<String, String> _accents = {
  'à': 'a',
  'â': 'a',
  'ä': 'a',
  'á': 'a',
  'ã': 'a',
  'å': 'a',
  'ç': 'c',
  'è': 'e',
  'é': 'e',
  'ê': 'e',
  'ë': 'e',
  'ì': 'i',
  'í': 'i',
  'î': 'i',
  'ï': 'i',
  'ñ': 'n',
  'ò': 'o',
  'ó': 'o',
  'ô': 'o',
  'ö': 'o',
  'õ': 'o',
  'ù': 'u',
  'ú': 'u',
  'û': 'u',
  'ü': 'u',
  'ÿ': 'y',
};

/// Minuscules, sans accents, espaces réduits : « Écru » et « ecru » sont un.
///
/// Doit rendre exactement ce que rend `normaliser` côté serveur, sans quoi la
/// fiche et la commande ne parleraient pas de la même déclinaison.
String normaliserValeur(Object? valeur) {
  final texte = (valeur ?? '').toString().trim().toLowerCase();
  final sansAccents = texte.split('').map((c) => _accents[c] ?? c).join();
  return sansAccents.replaceAll(RegExp(r'\s+'), ' ');
}

/// Les valeurs d'un choix ou d'une combinaison, normalisées, sans doublon.
Set<String> valeursNormalisees(Map<String, String> source) {
  final vues = <String>{};
  for (final valeur in source.values) {
    final n = normaliserValeur(valeur);
    if (n.isNotEmpty) vues.add(n);
  }
  return vues;
}

/// La déclinaison que vise un choix, ou `null`.
///
/// Une déclinaison correspond quand TOUTES ses valeurs sont dans le choix —
/// pas l'inverse : un vendeur qui ne suit son stock que par taille déclare
/// `{ tailles: 'M' }`, et le choix « M + Écru » tombe bien dessus. La plus
/// précise gagne, puis l'ordre alphabétique des valeurs départage, pour que
/// deux lectures du même choix désignent toujours la même déclinaison.
VarianteProduit? resoudreVariante(
  List<VarianteProduit> variantes,
  Map<String, String> choix,
) {
  if (variantes.isEmpty) return null;
  final choisies = valeursNormalisees(choix);

  VarianteProduit? gagnante;
  var meilleurScore = -1;
  String? meilleureSignature;

  for (final variante in variantes) {
    final valeurs = valeursNormalisees(variante.combinaison).toList()..sort();
    // Une déclinaison sans valeur correspondrait à tout : elle ne veut rien dire.
    if (valeurs.isEmpty) continue;
    if (!valeurs.every(choisies.contains)) continue;

    final signature = valeurs.join('|');
    if (valeurs.length > meilleurScore ||
        (valeurs.length == meilleurScore &&
            signature.compareTo(meilleureSignature!) < 0)) {
      gagnante = variante;
      meilleurScore = valeurs.length;
      meilleureSignature = signature;
    }
  }
  return gagnante;
}

/// Le stock restant pour chaque valeur proposée, par NOM affiché.
///
/// Rendu tel quel par le serveur (`stockParValeur`) : une valeur absente
/// n'est pas en rupture, elle n'est simplement pas suivie — la barrer
/// reviendrait à refuser une vente que le vendeur peut honorer.
Map<String, int> lireStockParValeur(dynamic brut) {
  if (brut is! Map) return const {};
  final parValeur = <String, int>{};
  brut.forEach((cle, valeur) {
    if (valeur is num) parValeur['$cle'] = valeur.toInt();
  });
  return parValeur;
}

/// Les valeurs déclinables d'une fiche, par clé de spécification.
///
/// `{ tailles: ['S','M'], couleurs: ['Écru'] }` — seules les LISTES comptent :
/// « matière : coton » est une information, pas une option à décliner. Les
/// couleurs sont réduites à leur nom, puisque c'est le nom qui circule du
/// panier à la commande.
///
/// Miroir de `valeursDesAttributs` côté serveur.
Map<String, List<String>> valeursDeclinables(Map<String, dynamic> attributs) {
  final parCle = <String, List<String>>{};
  attributs.forEach((cle, valeur) {
    if (valeur is! List) return;
    final valeurs = valeur
        .map((v) => v is Map ? (v['nom'] ?? v['code'] ?? '').toString() : '$v')
        .map((v) => v.trim())
        .where((v) => v.isNotEmpty)
        .toList();
    if (valeurs.isNotEmpty) parCle[cle] = valeurs;
  });
  return parCle;
}

/// La signature d'une combinaison : ses valeurs normalisées, triées, `ecru|m`.
///
/// C'est par elle que le serveur rapproche une déclinaison de celle qui existe
/// déjà en base, et c'est elle qui sert ici de clé stable à une ligne du
/// formulaire quand le vendeur change d'axes.
String signatureDe(Map<String, String> combinaison) {
  final valeurs = valeursNormalisees(combinaison).toList()..sort();
  return valeurs.join('|');
}

/// Toutes les combinaisons que donnent les axes retenus, dans l'ordre des
/// valeurs telles que le vendeur les a saisies.
///
/// `{tailles: [S, M], couleurs: [Écru]}` rend `[{S, Écru}, {M, Écru}]`.
/// Au-delà de [plafond] combinaisons, la liste est tronquée : ce n'est plus un
/// catalogue mais un tableur, et le serveur refuserait de toute façon.
List<Map<String, String>> combinaisonsDe(
  Map<String, List<String>> axes, {
  int plafond = 100,
}) {
  var resultat = <Map<String, String>>[{}];
  for (final entree in axes.entries) {
    final suivant = <Map<String, String>>[];
    for (final debut in resultat) {
      for (final valeur in entree.value) {
        if (suivant.length >= plafond) break;
        suivant.add({...debut, entree.key: valeur});
      }
    }
    resultat = suivant;
  }
  // Un seul élément vide veut dire « aucun axe » : il n'y a rien à décliner.
  return resultat.where((c) => c.isNotEmpty).toList();
}

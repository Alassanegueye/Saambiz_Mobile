import 'package:dio/dio.dart';

import '../../../core/constants/api_endpoints.dart';

/// Un avis laissé par un acheteur sur une boutique ou sur un produit.
class Avis {
  final String id;
  final int note;
  final String commentaire;
  final String auteur;
  final String? photoAuteur;
  final DateTime? date;

  /// L'auteur a réellement reçu la marchandise : commande livrée, paiement
  /// non remboursé. Vérifié à l'article près pour un avis produit — avoir
  /// commandé chez le vendeur ne dit pas qu'on a eu CET article-là, et c'est
  /// bien ce que le lecteur veut savoir.
  final bool achatVerifie;

  const Avis({
    required this.id,
    required this.note,
    required this.commentaire,
    required this.auteur,
    this.photoAuteur,
    this.date,
    this.achatVerifie = false,
  });

  factory Avis.fromJson(Map<String, dynamic> json) {
    // Le backend joint l'acheteur sous `acheteur` ; il peut manquer si le
    // compte a été supprimé depuis.
    final acheteur = json['acheteur'];
    final prenom = acheteur is Map ? (acheteur['prenom'] ?? '') : '';
    final nom = acheteur is Map ? (acheteur['nom'] ?? '') : '';
    final complet = '$prenom $nom'.trim();

    return Avis(
      id: json['id']?.toString() ?? '',
      note: (json['note'] is num) ? (json['note'] as num).toInt() : 0,
      commentaire: (json['commentaire'] ?? '').toString(),
      auteur: complet.isEmpty ? 'Client SaamBiz' : complet,
      photoAuteur: acheteur is Map ? acheteur['photoProfil']?.toString() : null,
      date: DateTime.tryParse(json['createdAt']?.toString() ?? ''),
      achatVerifie: json['achatVerifie'] == true,
    );
  }
}

/// Les avis d'une boutique OU d'un produit : la liste, la moyenne, le total.
///
/// La même forme sert les deux, parce que c'est la même chose qu'on lit. Ce
/// que les deux notes ne partagent pas, c'est leur compte : la note d'une
/// boutique ignore les avis de ses produits, et réciproquement. Noter le
/// vendeur et noter l'article sont deux jugements différents, et un article
/// raté ne doit pas faire baisser la note d'un commerçant qui livre bien.
class ListeAvis {
  final double moyenne;
  final int total;
  final List<Avis> avis;

  /// Combien d'avis par note : `{5: 12, 4: 3, …}`. Rendu pour les produits.
  ///
  /// Un 4,2 fait de quatre-vingts « 4 » ne se lit pas comme un 4,2 fait de
  /// moitié de « 5 » et moitié de « 3 », et ce n'est pas la même chose à
  /// savoir avant d'acheter.
  final Map<int, int> repartition;

  const ListeAvis({
    required this.moyenne,
    required this.total,
    required this.avis,
    this.repartition = const {},
  });

  static const vide = ListeAvis(moyenne: 0, total: 0, avis: []);

  factory ListeAvis.fromJson(Map<String, dynamic> data) {
    final brute = data['repartition'];
    final repartition = <int, int>{};
    if (brute is Map) {
      brute.forEach((cle, valeur) {
        final note = int.tryParse('$cle');
        if (note != null && valeur is num) repartition[note] = valeur.toInt();
      });
    }
    return ListeAvis(
      moyenne: (data['moyenne'] is num)
          ? (data['moyenne'] as num).toDouble()
          : 0,
      total: (data['total'] is num) ? (data['total'] as num).toInt() : 0,
      avis: (data['avis'] as List? ?? [])
          .whereType<Map>()
          .map((e) => Avis.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      repartition: repartition,
    );
  }
}

/// Accès aux avis (`/avis`), de boutique comme de produit.
class AvisRemoteDataSource {
  final Dio dio;
  const AvisRemoteDataSource(this.dio);

  /// Liste publique des avis d'une boutique, moyenne et total.
  ///
  /// Ouverte aux visiteurs sans compte.
  Future<ListeAvis> avisBoutique(String boutiqueId) async {
    final res = await dio.get(AvisEndpoints.boutique(boutiqueId));
    final data = res.data;
    if (data is! Map) return ListeAvis.vide;
    return ListeAvis.fromJson(Map<String, dynamic>.from(data));
  }

  /// Liste publique des avis d'un PRODUIT, moyenne, total et répartition.
  Future<ListeAvis> avisProduit(String produitId) async {
    final res = await dio.get(AvisEndpoints.produit(produitId));
    final data = res.data;
    if (data is! Map) return ListeAvis.vide;
    return ListeAvis.fromJson(Map<String, dynamic>.from(data));
  }

  /// L'avis de l'acheteur connecté sur cette boutique, s'il en a laissé un.
  ///
  /// `null` quand il n'en a pas encore : le backend répond alors `avis: null`,
  /// ce qui n'est pas une erreur.
  Future<Avis?> monAvis(String boutiqueId) async {
    final res = await dio.get(AvisEndpoints.monAvis(boutiqueId));
    return _lireUn(res.data);
  }

  /// L'avis de l'acheteur connecté sur ce produit, s'il en a laissé un.
  Future<Avis?> monAvisProduit(String produitId) async {
    final res = await dio.get(AvisEndpoints.monAvisProduit(produitId));
    return _lireUn(res.data);
  }

  static Avis? _lireUn(dynamic data) {
    final brut = data is Map ? data['avis'] : null;
    if (brut is! Map) return null;
    return Avis.fromJson(Map<String, dynamic>.from(brut));
  }

  /// Publie l'avis, ou met à jour celui qui existe déjà.
  ///
  /// Avec [produitId], l'avis porte sur l'article ; sans lui, sur la
  /// boutique. Le backend fait un `findOrCreate` : un même client ne peut pas
  /// noter deux fois le même article ni la même boutique, et renvoyer le
  /// formulaire revient à corriger son avis.
  Future<ListeAvis> laisser({
    String? boutiqueId,
    String? produitId,
    required int note,
    String? commentaire,
  }) async {
    final res = await dio.post(
      AvisEndpoints.avis,
      data: {
        if (boutiqueId != null && boutiqueId.isNotEmpty)
          'boutiqueId': boutiqueId,
        if (produitId != null && produitId.isNotEmpty) 'produitId': produitId,
        'note': note,
        if (commentaire != null && commentaire.trim().isNotEmpty)
          'commentaire': commentaire.trim(),
      },
    );
    final data = res.data;
    if (data is! Map) return ListeAvis.vide;
    // La réponse porte les statistiques à jour : l'écran peut les afficher
    // sans redemander la liste.
    return ListeAvis(
      moyenne: (data['moyenne'] is num)
          ? (data['moyenne'] as num).toDouble()
          : 0,
      total: (data['total'] is num) ? (data['total'] as num).toInt() : 0,
      avis: const [],
    );
  }

  /// Retire l'avis de l'acheteur connecté sur une boutique.
  Future<void> supprimer(String boutiqueId) async {
    await dio.delete(AvisEndpoints.boutique(boutiqueId));
  }

  /// Retire l'avis de l'acheteur connecté sur un produit.
  Future<void> supprimerProduit(String produitId) async {
    await dio.delete(AvisEndpoints.produit(produitId));
  }
}

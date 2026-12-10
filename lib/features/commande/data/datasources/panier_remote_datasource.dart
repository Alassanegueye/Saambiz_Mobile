import 'package:dio/dio.dart';

import '../../../../core/constants/api_endpoints.dart';
import '../models/panier_item.dart';

/// Le panier du compte, côté serveur.
///
/// ## Ce que le serveur garde, et ce qu'il ne garde pas
///
/// Il ne garde que l'identité des lignes : produit, options, quantité. Ni le
/// nom, ni le prix, ni la photo — il les relit sur le produit à chaque
/// lecture, et les rend à jour. C'est pourquoi [lire] rend des [PanierItem]
/// complets alors que [remplacer] n'envoie presque rien.
///
/// Conséquence voulue : un prix qui a changé pendant que le panier dormait
/// est le bon prix au retour, et un produit retiré de la vente n'est pas
/// silencieusement conservé.
class PanierRemoteDataSource {
  final Dio dio;
  const PanierRemoteDataSource(this.dio);

  /// Le panier du compte, prix et disponibilités à jour.
  Future<List<PanierItem>> lire() async {
    final res = await dio.get(PanierEndpoints.panier);
    return _lignes(res.data);
  }

  /// Le téléphone impose son panier au compte.
  ///
  /// Remplacement, et non fusion : l'écran du panier vit sur le téléphone, le
  /// client y supprime des lignes, et une fusion les ferait revenir.
  Future<List<PanierItem>> remplacer(List<PanierItem> items) async {
    final res = await dio.put(
      PanierEndpoints.panier,
      data: {'items': items.map(_versApi).toList()},
    );
    return _lignes(res.data);
  }

  /// À la connexion seulement : rapproche le panier posé sur l'appareil de
  /// celui qui dormait sur le compte.
  Future<List<PanierItem>> fusionner(List<PanierItem> items) async {
    final res = await dio.post(
      PanierEndpoints.fusion,
      data: {'items': items.map(_versApi).toList()},
    );
    return _lignes(res.data);
  }

  Future<void> vider() => dio.delete(PanierEndpoints.panier);

  /// Une ligne, réduite à ce que le serveur a besoin de savoir.
  Map<String, dynamic> _versApi(PanierItem it) => {
    'produitId': it.produitId,
    'quantite': it.quantite,
    if (it.options.isNotEmpty) 'options': it.options,
  };

  /// `{ success, data: { items: [...] } }` → la liste.
  ///
  /// Une liste VIDE est une réponse valable : le compte n'a rien, ou plus rien
  /// d'achetable. Une réponse sans `items` du tout, en revanche, n'est pas un
  /// panier vide — c'est une réponse qu'on n'a pas comprise (portail captif,
  /// page d'erreur rendue en 200, enveloppe changée). La rendre comme un
  /// panier vide ferait effacer le panier du client par
  /// `rapprocherAvecLeCompte`, qui remplace le panier local par ce qu'il
  /// reçoit. On lève donc, et l'appelant garde ce qu'il a.
  List<PanierItem> _lignes(dynamic data) {
    final enveloppe = (data is Map && data['data'] is Map)
        ? data['data'] as Map
        : (data is Map ? data : const {});
    final brut = enveloppe['items'];
    if (brut is! List) {
      throw const FormatException(
        'réponse de panier illisible : « items » absent',
      );
    }
    return brut
        .whereType<Map>()
        .map((e) => PanierItem.fromJson(Map<String, dynamic>.from(e)))
        .where((e) => e.produitId.isNotEmpty)
        .toList();
  }
}

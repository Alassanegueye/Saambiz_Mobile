import 'package:dio/dio.dart';

import '../../../../core/constants/api_endpoints.dart';
import '../models/frais_livraison_model.dart';

abstract class FraisLivraisonRemoteDataSource {
  /// Le tarif du vendeur connecté, ou l'absence de tarif — les deux sont des
  /// réponses normales du serveur, pas une erreur.
  Future<EtatFraisLivraison> mesFrais();

  /// Premier tarif. Le serveur refuse le second (409) : c'est lui qui tient
  /// l'unicité, l'application ne fait que cacher le bouton.
  Future<EtatFraisLivraison> creer(int montant);

  Future<EtatFraisLivraison> modifier(int montant);
}

class FraisLivraisonRemoteDataSourceImpl
    implements FraisLivraisonRemoteDataSource {
  final Dio dio;
  FraisLivraisonRemoteDataSourceImpl(this.dio);

  EtatFraisLivraison _lire(dynamic data) => EtatFraisLivraison.fromJson(
    data is Map ? Map<String, dynamic>.from(data) : const {},
  );

  @override
  Future<EtatFraisLivraison> mesFrais() async {
    final res = await dio.get(FraisLivraisonEndpoints.fraisLivraison);
    return _lire(res.data);
  }

  @override
  Future<EtatFraisLivraison> creer(int montant) async {
    final res = await dio.post(
      FraisLivraisonEndpoints.fraisLivraison,
      data: {'montant': montant},
    );
    return _lire(res.data);
  }

  @override
  Future<EtatFraisLivraison> modifier(int montant) async {
    final res = await dio.put(
      FraisLivraisonEndpoints.fraisLivraison,
      data: {'montant': montant},
    );
    return _lire(res.data);
  }
}

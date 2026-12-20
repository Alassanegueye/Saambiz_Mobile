import 'package:dio/dio.dart';

import '../../../core/constants/api_endpoints.dart';
import 'models/portefeuille_models.dart';

/// Le portefeuille du vendeur, côté réseau.
///
/// Un service direct plutôt qu'un BLoC : l'écran lit trois choses au
/// chargement et en écrit une sur demande. Un bloc ajouterait trois fichiers
/// d'états pour la même séquence, sans rien rendre de plus lisible.
///
/// Les erreurs ne sont pas avalées ici — c'est l'écran qui les montre, avec
/// le message du serveur. Un « solde insuffisant » ou un « demande déjà en
/// cours » est écrit côté serveur, et c'est lui qui doit s'afficher : il peut
/// être corrigé pour tous les téléphones sans publier de version.
class PortefeuilleService {
  final Dio dio;
  const PortefeuilleService(this.dio);

  /// `{ success, message, data: {...} }` → `data`, ou la racine si l'enveloppe
  /// manque.
  Map<String, dynamic> _data(dynamic brut) {
    if (brut is Map && brut['data'] is Map) {
      return Map<String, dynamic>.from(brut['data'] as Map);
    }
    if (brut is Map) return Map<String, dynamic>.from(brut);
    return const {};
  }

  /// Ce que la plateforme doit, et si un virement peut être demandé.
  Future<ResumePortefeuille> resume() async {
    final res = await dio.get(PortefeuilleEndpoints.portefeuille);
    return ResumePortefeuille.fromJson(_data(res.data));
  }

  /// L'historique des mouvements, page par page.
  Future<List<MouvementPortefeuille>> mouvements({int page = 1}) async {
    final res = await dio.get(
      PortefeuilleEndpoints.mouvements,
      queryParameters: {'page': page},
    );
    final brut = _data(res.data)['mouvements'];
    if (brut is! List) return const [];
    return brut
        .whereType<Map>()
        .map(
          (e) => MouvementPortefeuille.fromJson(Map<String, dynamic>.from(e)),
        )
        .toList();
  }

  /// Les demandes de virement passées.
  Future<List<Versement>> versements({int page = 1}) async {
    final res = await dio.get(
      PortefeuilleEndpoints.versements,
      queryParameters: {'page': page},
    );
    final brut = _data(res.data)['versements'];
    if (brut is! List) return const [];
    return brut
        .whereType<Map>()
        .map((e) => Versement.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Demande un virement. Le serveur réserve le montant aussitôt.
  Future<Versement> demander({
    required double montant,
    required String methode,
    required String numero,
  }) async {
    final res = await dio.post(
      PortefeuilleEndpoints.versements,
      data: {'montant': montant, 'methode': methode, 'numero': numero},
    );
    return Versement.fromJson(_data(res.data));
  }
}

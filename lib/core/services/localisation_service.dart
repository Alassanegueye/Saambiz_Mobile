import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../injection_container.dart';
import '../utils/app_logger.dart';

/// Dernière position connue, conservée localement.
/// Sert aux invités, qui n'ont pas de ligne de préférences côté serveur.
const String kLatitudeKey = 'client_latitude';
const String kLongitudeKey = 'client_longitude';
const String kLocalisationDemandeeKey = 'localisation_demandee';

/// Change de valeur dès qu'une position vient d'être relevée.
///
/// Les écrans qui rangent par distance s'y abonnent pour se recharger tout
/// de suite : la géolocalisation s'active depuis l'onglet Compte, alors que
/// la section « Près de chez vous » vit dans l'onglet Accueil.
///
/// L'oubli de la position ([LocalisationService.oublierPosition]) ne le fait
/// pas bouger : il n'arrive qu'à la déconnexion, où ces écrans disparaissent.
final ValueNotifier<int> revisionPositionClient = ValueNotifier<int>(0);

/// Âge maximal du dernier point connu du système pour qu'il serve de repli
/// quand le relevé expire. Dix minutes : de quoi couvrir un relevé manqué en
/// intérieur, pas de quoi hériter d'un déplacement de la veille.
const Duration kFraicheurDernierPoint = Duration(minutes: 10);

/// Position du client, pour lui proposer les boutiques proches.
///
/// Tout est facultatif : un refus n'empêche rien, l'accueil se contente
/// alors des centres d'intérêt. C'est pourquoi aucune méthode ne lève
/// elles retournent `null` et l'appelant continue.
class LocalisationService {
  const LocalisationService();

  /// Demande l'autorisation puis relève la position, SANS la retenir.
  ///
  /// C'est ce qu'il faut quand la position relevée n'est pas celle du client
  /// sur ce téléphone : un vendeur qui enregistre l'adresse de sa boutique
  /// se tient dedans, mais sa boutique n'est pas pour autant son domicile.
  ///
  /// Retourne `null` si le service est coupé, l'autorisation refusée, ou le
  /// relevé impossible. L'appelant distingue ces cas avec [Geolocator] pour
  /// expliquer la bonne chose ; voir `activer_localisation.dart`.
  Future<Position?> releverPosition() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return null;
      }

      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 12),
        ),
      );
    } catch (e) {
      // Le relevé a expiré (en intérieur, GPS faible). Le dernier point
      // connu du système sauve la mise, mais seulement s'il est frais : une
      // position d'hier placerait une boutique dans une autre ville, et une
      // mauvaise position est pire que pas de position du tout.
      logDebug('localisation indisponible: $e');
      try {
        final dernier = await Geolocator.getLastKnownPosition();
        if (dernier == null) return null;
        final age = DateTime.now().difference(dernier.timestamp).abs();
        return age <= kFraicheurDernierPoint ? dernier : null;
      } catch (_) {
        return null;
      }
    }
  }

  /// Relève la position du client et la retient sur ce téléphone.
  /// Retourne `null` dans les mêmes cas que [releverPosition].
  Future<Position?> demanderPosition() async {
    final position = await releverPosition();
    if (position != null) {
      await _memoriser(position.latitude, position.longitude);
    }
    return position;
  }

  /// Oublie la dernière position relevée.
  ///
  /// Appelée quand un compte quitte le téléphone : latitude et longitude
  /// disent le domicile ou le lieu de travail de la personne, et n'ont rien
  /// à faire là pour le compte suivant. Elles sont relevées à nouveau au
  /// premier besoin ; `kLocalisationDemandeeKey` reste, pour ne pas
  /// redemander l'autorisation à l'utilisateur suivant comme si c'était la
  /// première fois.
  static Future<void> oublierPosition(SharedPreferences prefs) async {
    try {
      await prefs.remove(kLatitudeKey);
      await prefs.remove(kLongitudeKey);
    } catch (_) {
      /* non bloquant */
    }
  }

  Future<void> _memoriser(double latitude, double longitude) async {
    try {
      final prefs = sl<SharedPreferences>();
      await prefs.setDouble(kLatitudeKey, latitude);
      await prefs.setDouble(kLongitudeKey, longitude);
      await prefs.setBool(kLocalisationDemandeeKey, true);
      // Rangée : les écrans abonnés peuvent la relire.
      revisionPositionClient.value++;
    } catch (_) {
      /* non bloquant */
    }
  }

  /// Position retenue au dernier passage, sans redemander l'autorisation.
  ({double latitude, double longitude})? positionMemorisee() {
    try {
      final prefs = sl<SharedPreferences>();
      final lat = prefs.getDouble(kLatitudeKey);
      final lng = prefs.getDouble(kLongitudeKey);
      if (lat == null || lng == null) return null;
      return (latitude: lat, longitude: lng);
    } catch (_) {
      return null;
    }
  }

  /// Vrai si l'écran d'autorisation a déjà été présenté : on ne le repropose
  /// pas à chaque ouverture, un refus doit être respecté.
  bool dejaDemandee() {
    try {
      return sl<SharedPreferences>().getBool(kLocalisationDemandeeKey) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> marquerDemandee() async {
    try {
      await sl<SharedPreferences>().setBool(kLocalisationDemandeeKey, true);
    } catch (_) {
      /* non bloquant */
    }
  }
}

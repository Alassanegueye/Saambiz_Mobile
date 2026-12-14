/// Le relevé de position, et ce qu'il retient.
///
/// Deux gestes longtemps confondus en un seul :
///
///  - `releverPosition()` rend un point sans le retenir. C'est ce qu'il faut
///    pour la boutique d'un vendeur : il la déclare depuis son commerce,
///    mais ce commerce n'est pas son domicile, et le téléphone ne doit pas
///    l'enregistrer comme la position du client.
///  - `demanderPosition()` retient, et prévient les écrans qui rangent par
///    distance.
///
/// Et le repli : quand le relevé expire — en intérieur, GPS faible —, le
/// dernier point connu du système sauve la mise, à condition d'être frais.
/// Une position de la veille placerait une boutique dans une autre ville, et
/// une mauvaise position est pire que pas de position du tout.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator_platform_interface/geolocator_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:saambiz/core/services/localisation_service.dart';
import 'package:saambiz/injection_container.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Un GPS de laboratoire : on lui dit quoi répondre, et il note ce qu'on lui
/// a demandé.
class _FauxGps extends GeolocatorPlatform with MockPlatformInterfaceMixin {
  bool serviceActif = true;
  LocationPermission permission = LocationPermission.whileInUse;

  /// `null` fait échouer le relevé, comme une expiration.
  Position? position;
  Position? dernierPoint;

  @override
  Future<bool> isLocationServiceEnabled() async => serviceActif;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async => permission;

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async {
    final p = position;
    if (p == null) throw TimeoutException();
    return p;
  }

  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async => dernierPoint;
}

Position _point(DateTime quand) => Position(
  latitude: 14.6928,
  longitude: -17.4467,
  timestamp: quand,
  accuracy: 20,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FauxGps gps;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    if (!sl.isRegistered<SharedPreferences>()) {
      sl.registerSingleton<SharedPreferences>(
        await SharedPreferences.getInstance(),
      );
    }
    gps = _FauxGps()..position = _point(DateTime.now());
    GeolocatorPlatform.instance = gps;
  });

  group('Relever sans retenir', () {
    test('la position d’une boutique ne devient pas celle du client', () async {
      final p = await const LocalisationService().releverPosition();

      expect(p, isNotNull);
      expect(
        const LocalisationService().positionMemorisee(),
        isNull,
        reason: 'un relevé de boutique n’a rien à faire dans les préférences',
      );
    });

    test('demanderPosition, elle, retient et prévient les écrans', () async {
      final avant = revisionPositionClient.value;

      await const LocalisationService().demanderPosition();

      expect(const LocalisationService().positionMemorisee(), isNotNull);
      expect(revisionPositionClient.value, greaterThan(avant));
    });
  });

  group('Quand le relevé échoue', () {
    test('un dernier point frais sauve la mise', () async {
      gps.position = null;
      gps.dernierPoint = _point(
        DateTime.now().subtract(const Duration(minutes: 2)),
      );

      expect(await const LocalisationService().releverPosition(), isNotNull);
    });

    test('un dernier point trop vieux est refusé', () async {
      gps.position = null;
      gps.dernierPoint = _point(
        DateTime.now().subtract(kFraicheurDernierPoint * 2),
      );

      expect(
        await const LocalisationService().releverPosition(),
        isNull,
        reason: 'mieux vaut pas de position qu’une position d’hier',
      );
    });

    test('sans dernier point, rien', () async {
      gps.position = null;
      gps.dernierPoint = null;

      expect(await const LocalisationService().releverPosition(), isNull);
    });
  });

  group('Ce qui arrête le relevé avant même de commencer', () {
    test('le service du téléphone est coupé', () async {
      gps.serviceActif = false;

      expect(await const LocalisationService().releverPosition(), isNull);
    });

    test('l’autorisation est refusée pour de bon', () async {
      gps.permission = LocationPermission.deniedForever;

      expect(await const LocalisationService().releverPosition(), isNull);
    });
  });
}

/// Ce que lève un relevé qui n'aboutit pas dans le temps imparti.
class TimeoutException implements Exception {}

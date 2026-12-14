import 'dart:async';

import 'package:saambiz/core/widgets/messages.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../../features/home/data/datasources/accueil_remote_datasource.dart';
import '../../injection_container.dart';
import '../services/localisation_service.dart';

/// La position du client est-elle connue sur ce téléphone ?
bool localisationActivee() =>
    const LocalisationService().positionMemorisee() != null;

/// Demande l'autorisation de localisation et relève la position, depuis un
/// bouton « Activer la géolocalisation » (accueil, profil).
///
/// Renvoie `true` si la position est obtenue. Sinon, un bandeau explique
/// pourquoi et propose d'ouvrir les réglages quand ils peuvent y changer
/// quelque chose.
///
/// [invite] : un visiteur sans compte n'a pas de ligne de préférences côté
/// serveur ; sa position ne vit que sur ce téléphone.
Future<bool> activerLocalisation(
  BuildContext context, {
  bool invite = false,
}) async {
  final position = await const LocalisationService().demanderPosition();

  if (position != null && !invite) {
    // La position suit le compte d'un appareil à l'autre, comme à
    // l'inscription (`signup/localisation_page.dart`). Sans attendre : le
    // bandeau ne doit pas dépendre d'un aller-retour réseau, et le
    // datastore avale déjà ses erreurs.
    unawaited(
      AccueilRemoteDataSource(sl<Dio>()).majPreferences(
        latitude: position.latitude,
        longitude: position.longitude,
      ),
    );
  }

  if (!context.mounted) return position != null;
  if (position != null) {
    afficherSucces(
      context,
      'Géolocalisation activée : voici les boutiques proches.',
    );
    return true;
  }
  await afficherEchecLocalisation(context);
  return false;
}

/// Explique un relevé manqué par son vrai motif.
///
/// Trois cas, longtemps confondus en un seul : le service du téléphone est
/// coupé, l'autorisation manque, ou le relevé n'a rien donné alors que tout
/// est en règle (en intérieur, GPS faible). Dans ce dernier cas, envoyer la
/// personne dans les réglages la ferait chercher un interrupteur déjà bon.
Future<void> afficherEchecLocalisation(BuildContext context) async {
  final serviceCoupe = !await Geolocator.isLocationServiceEnabled();
  final permission = await Geolocator.checkPermission();
  final refusee =
      permission == LocationPermission.denied ||
      permission == LocationPermission.deniedForever;

  if (!context.mounted) return;
  final messager = ScaffoldMessenger.of(context)..clearSnackBars();

  if (!serviceCoupe && !refusee) {
    messager.showSnackBar(
      const SnackBar(
        content: Text(
          'Position introuvable pour le moment. Réessayez dehors, ou dans un instant.',
        ),
      ),
    );
    return;
  }

  messager.showSnackBar(
    SnackBar(
      content: Text(
        serviceCoupe
            ? 'La localisation de votre téléphone est désactivée.'
            : 'SaamBiz n\'a pas l\'autorisation d\'utiliser votre position.',
      ),
      action: SnackBarAction(
        label: 'Réglages',
        onPressed: () {
          _RepriseApresReglages.armer();
          if (serviceCoupe) {
            Geolocator.openLocationSettings();
          } else {
            Geolocator.openAppSettings();
          }
        },
      ),
    ),
  );
}

/// Le retour des réglages système.
///
/// Quelqu'un qui vient d'autoriser la localisation revient dans une
/// application qui n'en sait rien, et devrait retrouver le bouton pour
/// recommencer. On retente donc le relevé une fois, au premier retour au
/// premier plan ; en cas de succès, [revisionPositionClient] prévient les
/// écrans concernés. Une seule fois : un refus assumé doit être respecté.
class _RepriseApresReglages with WidgetsBindingObserver {
  static final _RepriseApresReglages _instance = _RepriseApresReglages._();
  _RepriseApresReglages._();

  bool _enAttente = false;

  static void armer() {
    if (_instance._enAttente) return;
    _instance._enAttente = true;
    WidgetsBinding.instance.addObserver(_instance);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState etat) {
    if (etat != AppLifecycleState.resumed || !_enAttente) return;
    _enAttente = false;
    WidgetsBinding.instance.removeObserver(this);
    unawaited(const LocalisationService().demanderPosition());
  }
}

import 'package:flutter/material.dart';
import 'package:toastification/toastification.dart';

import '../connection/auth_interceptor.dart';
import '../models/message_serveur.dart';
import '../theme/police.dart';

/// Confirme à l'utilisateur qu'une action a bien abouti (enregistrement,
/// suppression, envoi…) : un bandeau en haut de l'écran, avec un titre
/// (« Succès » par défaut) et l'explication en dessous.
///
/// Le bandeau s'affiche dans l'overlay du navigateur racine : il reste
/// visible même si l'écran se ferme juste après (formulaire qui revient en
/// arrière). Un nouveau bandeau remplace le précédent au lieu de s'empiler.
void afficherSucces(
  BuildContext context,
  String message, {
  String titre = 'Succès',
}) {
  _afficher(context, titre, message, ToastificationType.success);
}

/// Affiche un bandeau de réussite écrit par le SERVEUR, tel quel.
///
/// Rien ne s'affiche quand le serveur n'a rien envoyé (`null`) : l'application
/// n'écrit pas de phrase à sa place — elle en inventerait une moins juste, et
/// la vraie formulation cesserait d'être modifiable sans publier une nouvelle
/// version.
void afficherSuccesServeur(BuildContext context, MessageServeur? message) {
  if (message == null) return;
  if (message.titre.isEmpty) {
    afficherSucces(context, message.message);
  } else {
    afficherSucces(context, message.message, titre: message.titre);
  }
}

/// Pendant de [afficherSucces] pour un échec (titre « Erreur » par défaut).
void afficherErreur(
  BuildContext context,
  String message, {
  String titre = 'Erreur',
}) {
  _afficher(context, titre, message, ToastificationType.error);
}

/// Information neutre (titre « Information » par défaut).
void afficherInfo(
  BuildContext context,
  String message, {
  String titre = 'Information',
}) {
  _afficher(context, titre, message, ToastificationType.info);
}

/// Un champ reste à remplir ou à choisir : bandeau OR, pas rouge.
///
/// Un formulaire incomplet n'est pas une panne. Le rouge et le mot
/// « Erreur » disaient à l'utilisateur que quelque chose s'était mal passé,
/// alors qu'il lui restait simplement un geste à faire — et ils ne disaient
/// pas lequel. L'or de la marque le distingue des vrais échecs (réseau,
/// refus du serveur), qui gardent le rouge.
///
/// [message] vient de [Champ] : il nomme le champ AVANT de dire quoi faire.
/// [titre] dit ce qu'il reste à faire, jamais « Erreur ».
void afficherChampManquant(
  BuildContext context,
  String message, {
  String titre = 'Il reste à compléter',
}) {
  _afficher(context, titre, message, ToastificationType.warning);
}

ToastificationItem? _dernier;

const _vert = Color(0xFF12805C);
const _rouge = Color(0xFFD93A2B);
const _bleu = Color(0xFF01154B);
const _or = Color(0xFFFBB900);

void _afficher(
  BuildContext context,
  String titre,
  String message,
  ToastificationType type,
) {
  final overlay =
      AuthInterceptor.navigatorKey.currentState?.overlay ??
      Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;

  final couleur = switch (type) {
    ToastificationType.success => _vert,
    ToastificationType.error => _rouge,
    ToastificationType.warning => _or,
    _ => _bleu,
  };
  // Sur l'or, le blanc ne se lit pas : c'est le marine qui écrit.
  final encre = type == ToastificationType.warning ? _bleu : Colors.white;

  // Le bandeau précédent s'efface. Il n'entre dans la liste qu'à l'image
  // suivante : on le retire donc après ce passage, pas tout de suite.
  final precedent = _dernier;
  if (precedent != null) {
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => toastification.dismiss(precedent, showRemoveAnimation: false),
    );
  }
  _dernier = toastification.show(
    overlayState: overlay,
    type: type,
    alignment: Alignment.topCenter,
    title: Text(
      titre,
      style: TextStyle(
        fontFamily: kPolice,
        fontWeight: FontWeight.w800,
        fontSize: 15,
        color: encre,
      ),
    ),
    description: Text(
      message,
      style: TextStyle(
        fontFamily: kPolice,
        fontSize: 13.5,
        height: 1.3,
        color: encre,
      ),
    ),
    // Fond de couleur, texte et icône dans l'encre qui s'y lit.
    primaryColor: encre,
    backgroundColor: couleur,
    foregroundColor: encre,
    autoCloseDuration: Duration(
      seconds: type == ToastificationType.success ? 3 : 5,
    ),
    showProgressBar: true,
    progressBarTheme: ProgressIndicatorThemeData(
      color: encre.withValues(alpha: 0.85),
      linearTrackColor: encre.withValues(alpha: 0.25),
    ),
    closeOnClick: true,
    dragToClose: true,
    borderRadius: BorderRadius.circular(16),
  );
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/features/home/domain/entities/notification_model.dart';
import 'package:saambiz/features/notifications/presentation/pages/notifications_page.dart';

NotificationModel _n(String type, {Map<String, dynamic> donnees = const {}}) =>
    NotificationModel(
      id: 'n',
      titre: 't',
      message: 'm',
      date: DateTime(2026, 11, 17),
      lue: false,
      type: type,
      donnees: donnees,
    );

void main() {
  group('Groupes par jour', () {
    // Le 17 novembre 2026 est un mardi.
    final midi = DateTime(2026, 11, 17, 12);

    test('aujourd’hui et hier gardent leur nom, avec la date', () {
      expect(
        libelleJourNotification(DateTime(2026, 11, 17, 8), maintenant: midi),
        'Aujourd’hui · 17 nov.',
      );
      expect(
        libelleJourNotification(DateTime(2026, 11, 16, 23), maintenant: midi),
        'Hier · 16 nov.',
      );
    });

    test('au-delà, le jour de la semaine et la date', () {
      // L'écran se filtre par période : « Cette semaine » ne permettait pas
      // de vérifier ce qu'on avait demandé.
      expect(
        libelleJourNotification(DateTime(2026, 11, 12), maintenant: midi),
        'Jeudi 12 nov.',
      );
      expect(
        libelleJourNotification(DateTime(2026, 11, 1), maintenant: midi),
        'Dimanche 1 nov.',
      );
    });

    test('une autre année est écrite, celle en cours non', () {
      expect(
        libelleJourNotification(DateTime(2025, 12, 24), maintenant: midi),
        'Mercredi 24 déc. 2025',
      );
    });
  });

  group('Icône d’une notification', () {
    test('chaque type a la sienne', () {
      expect(
        apparenceNotification(_n('commande')).icone,
        Icons.receipt_long_rounded,
      );
      expect(
        apparenceNotification(_n('promotion')).icone,
        Icons.local_offer_rounded,
      );
      expect(
        apparenceNotification(_n('nouveau_produit')).icone,
        Icons.new_releases_rounded,
      );
      expect(
        apparenceNotification(_n('abonnement')).icone,
        Icons.workspace_premium_rounded,
      );
    });

    test('un message (interlocuteur, sans type) a la bulle', () {
      expect(
        apparenceNotification(
          _n('systeme', donnees: {'interlocuteurId': 'v1'}),
        ).icone,
        Icons.chat_bubble_rounded,
      );
    });

    test('une commande qui nomme un interlocuteur reste une commande', () {
      // Même règle que l'écran à ouvrir : le type passe avant.
      expect(
        apparenceNotification(
          _n(
            'commande',
            donnees: {'commandeId': 'c1', 'interlocuteurId': 'v1'},
          ),
        ).icone,
        Icons.receipt_long_rounded,
      );
    });
  });
}

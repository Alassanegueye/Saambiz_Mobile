import 'package:equatable/equatable.dart';

import '../filtres_notifications.dart';

abstract class NotificationsEvent extends Equatable {
  @override
  List<Object?> get props => [];
}

class LoadNotifications extends NotificationsEvent {
  /// Page demandée : le serveur en rend dix à la fois.
  final int page;

  /// Les réglages à appliquer. Nuls : ceux en cours sont conservés — c'est
  /// ce qui permet à un rechargement interne (notification touchée, arrivée
  /// en temps réel) de ne pas effacer le filtre posé par la personne.
  final FiltresNotifications? filtres;

  LoadNotifications({this.page = 1, this.filtres});
  @override
  List<Object?> get props => [page, filtres];
}

class LoadNombreNonLues extends NotificationsEvent {}

class MarquerToutesLues extends NotificationsEvent {}

class MarquerNotificationLue extends NotificationsEvent {
  final String id;
  MarquerNotificationLue(this.id);
  @override
  List<Object?> get props => [id];
}

/// Notification reçue en temps réel via le socket (événement `notification:new`).
class NotificationRecueTempsReel extends NotificationsEvent {
  final Map<String, dynamic> data;
  NotificationRecueTempsReel(this.data);
  @override
  List<Object?> get props => [data];
}

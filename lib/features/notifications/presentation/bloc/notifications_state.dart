import 'package:saambiz/core/widgets/barre_pagination.dart';
import 'package:equatable/equatable.dart';

import '../../../home/domain/entities/notification_model.dart';
import '../filtres_notifications.dart';

abstract class NotificationsState extends Equatable {
  @override
  List<Object?> get props => [];
}

class NotificationsInitial extends NotificationsState {}

class NotificationsLoading extends NotificationsState {}

class NotificationsLoaded extends NotificationsState {
  final List<NotificationModel> notifications;

  /// Confirmation d'une action (« tout marquer comme lu »), `null` sinon.
  final String? succes;

  /// Où l'on est dans la liste. Une page unique replie la barre.
  final Pagination pagination;

  /// Les réglages qui ont produit cette liste. L'écran s'en sert pour dire
  /// ce qu'il montre quand le résultat est vide : « aucune notification sur
  /// cette période » n'est pas « aucune notification ».
  final FiltresNotifications filtres;

  /// Le nombre de notifications non lues, toutes pages et tous filtres
  /// confondus. Compté par le serveur : les compter dans la page affichée
  /// annoncerait « 3 non lues » à qui en a quarante.
  final int nonLues;

  /// Une nouvelle liste est en route (changement de filtre, de page). Les
  /// lignes affichées sont encore celles d'avant : on garde l'écran plein,
  /// avec un fil de progression, plutôt que de le vider.
  final bool enChargement;

  NotificationsLoaded(
    this.notifications, {
    this.succes,
    this.pagination = const Pagination(),
    this.filtres = const FiltresNotifications(),
    this.nonLues = 0,
    this.enChargement = false,
  });
  @override
  List<Object?> get props => [
    notifications,
    succes,
    pagination.page,
    pagination.pages,
    filtres,
    nonLues,
    enChargement,
  ];
}

class NombreNonLuesLoaded extends NotificationsState {
  final int nombre;
  NombreNonLuesLoaded(this.nombre);
  @override
  List<Object?> get props => [nombre];
}

class NotificationsError extends NotificationsState {
  final String message;
  NotificationsError(this.message);
  @override
  List<Object?> get props => [message];
}

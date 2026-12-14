import 'package:flutter_bloc/flutter_bloc.dart';

import '../../data/repositories/notifications_repository.dart';
import '../filtres_notifications.dart';
import 'notifications_event.dart';
import 'notifications_state.dart';

class NotificationsBloc extends Bloc<NotificationsEvent, NotificationsState> {
  final NotificationsRepository repository;

  /// Les réglages en cours, et la page ouverte.
  ///
  /// Ils sont tenus ici parce que trois événements rechargent la liste sans
  /// que personne ne les redonne : une notification touchée, une arrivée en
  /// temps réel, un retour d'écran. Sans cette mémoire, chacun de ces
  /// rechargements ramènerait la liste entière sous les yeux de quelqu'un
  /// qui venait de filtrer.
  FiltresNotifications _filtres = const FiltresNotifications();
  int _page = 1;

  /// Dernier nombre de non lues connu, gardé entre deux chargements pour que
  /// l'en-tête ne retombe pas à zéro le temps d'un aller-retour.
  int _nonLues = 0;

  NotificationsBloc(this.repository) : super(NotificationsInitial()) {
    on<LoadNotifications>(_onLoad);
    on<LoadNombreNonLues>(_onLoadNonLues);
    on<MarquerToutesLues>(_onMarquerToutesLues);
    on<MarquerNotificationLue>(_onMarquerLue);
    on<NotificationRecueTempsReel>(_onRecueTempsReel);
  }

  Future<void> _onLoad(
    LoadNotifications event,
    Emitter<NotificationsState> emit,
  ) async {
    _filtres = event.filtres ?? _filtres;
    _page = event.page;

    // Premier chargement : la roue. Ensuite, on garde les lignes à l'écran
    // et on signale seulement que la suite arrive — changer de filtre ne
    // doit pas faire clignoter la page entière.
    final avant = state;
    if (avant is NotificationsLoaded) {
      emit(
        NotificationsLoaded(
          avant.notifications,
          pagination: avant.pagination,
          filtres: _filtres,
          nonLues: avant.nonLues,
          enChargement: true,
        ),
      );
    } else {
      emit(NotificationsLoading());
    }

    final result = await repository.notifications(
      page: _page,
      filtres: _filtres,
    );
    result.fold(
      (f) => emit(NotificationsError(f.errorMessage)),
      (page) => emit(
        NotificationsLoaded(
          page.notifications,
          pagination: page.pagination,
          filtres: _filtres,
          nonLues: _nonLues,
        ),
      ),
    );
    await _rafraichirNonLues(emit);
  }

  /// Le compteur de non lues, demandé après la liste.
  ///
  /// Il est à part parce qu'il ne dépend ni de la page ni des filtres : c'est
  /// « combien de choses attendent d'être lues », l'en-tête de l'écran et la
  /// pastille de la puce. Son échec ne vaut pas erreur d'écran — la liste,
  /// elle, est arrivée : on garde alors le dernier nombre connu.
  Future<void> _rafraichirNonLues(Emitter<NotificationsState> emit) async {
    final courant = state;
    if (courant is! NotificationsLoaded) return;
    final compte = await repository.nombreNonLues();
    compte.fold((_) {}, (n) {
      _nonLues = n;
      final etat = state;
      if (etat is NotificationsLoaded && etat.nonLues != n) {
        emit(
          NotificationsLoaded(
            etat.notifications,
            pagination: etat.pagination,
            filtres: etat.filtres,
            nonLues: n,
            succes: etat.succes,
            enChargement: etat.enChargement,
          ),
        );
      }
    });
  }

  Future<void> _onLoadNonLues(
    LoadNombreNonLues event,
    Emitter<NotificationsState> emit,
  ) async {
    final result = await repository.nombreNonLues();
    result.fold(
      (f) => emit(NotificationsError(f.errorMessage)),
      (n) => emit(NombreNonLuesLoaded(n)),
    );
  }

  Future<void> _onMarquerToutesLues(
    MarquerToutesLues event,
    Emitter<NotificationsState> emit,
  ) async {
    final result = await repository.marquerToutesLues();
    if (result.isLeft()) {
      result.fold((f) => emit(NotificationsError(f.errorMessage)), (_) {});
      return;
    }
    // On revient a la premiere page : « tout marquer comme lu » change
    // l'etat de chaque element, et rester sur la page sept n'aurait aucun
    // sens apres une action qui concerne toute la liste.
    _page = 1;
    final liste = await repository.notifications(filtres: _filtres);
    liste.fold(
      (f) => emit(NotificationsError(f.errorMessage)),
      (page) => emit(
        NotificationsLoaded(
          page.notifications,
          pagination: page.pagination,
          filtres: _filtres,
          nonLues: 0,
          succes: 'Toutes vos notifications sont marquées comme lues.',
        ),
      ),
    );
    _nonLues = 0;
  }

  Future<void> _onMarquerLue(
    MarquerNotificationLue event,
    Emitter<NotificationsState> emit,
  ) async {
    final result = await repository.marquerLue(event.id);
    result.fold(
      (f) => emit(NotificationsError(f.errorMessage)),
      // La page ouverte est conservée : toucher la quatrième notification de
      // la page trois ne doit pas renvoyer au début de la liste.
      (_) => add(LoadNotifications(page: _page)),
    );
  }

  Future<void> _onRecueTempsReel(
    NotificationRecueTempsReel event,
    Emitter<NotificationsState> emit,
  ) async {
    // Une nouvelle notification est arrivée : elle est en tête de liste, donc
    // visible seulement depuis la première page.
    add(LoadNotifications());
  }
}

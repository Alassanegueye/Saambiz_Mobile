import 'package:saambiz/core/widgets/barre_pagination.dart';
import 'package:equatable/equatable.dart';

import '../../data/models/message_model.dart';
import '../filtres_conversations.dart';

abstract class MessagerieState extends Equatable {
  @override
  List<Object?> get props => [];
}

class MessagerieInitial extends MessagerieState {}

class MessagerieLoading extends MessagerieState {}

class ConversationsLoaded extends MessagerieState {
  final List<ConversationModel> conversations;

  /// Où l'on est dans la liste. Une page unique replie la barre.
  final Pagination pagination;

  /// Les réglages qui ont produit cette liste : l'écran les redessine en
  /// puces, et sait distinguer « aucune conversation » de « aucune
  /// conversation qui corresponde ».
  final FiltresConversations filtres;

  /// Une requête est partie, mais la liste précédente reste affichée. Un
  /// filtre qui vide l'écran le temps d'un aller-retour se lit comme une
  /// boîte vide, et on croit avoir tout perdu.
  final bool enChargement;

  ConversationsLoaded(
    this.conversations, [
    this.pagination = const Pagination(),
    this.filtres = const FiltresConversations(),
    this.enChargement = false,
  ]);
  @override
  List<Object?> get props => [
    conversations,
    pagination.page,
    pagination.pages,
    filtres,
    enChargement,
  ];
}

class HistoriqueLoaded extends MessagerieState {
  final String userId;
  final List<MessageModel> messages;
  HistoriqueLoaded(this.userId, this.messages);
  @override
  List<Object?> get props => [userId, messages];
}

class NombreNonLusLoaded extends MessagerieState {
  final int nombre;
  NombreNonLusLoaded(this.nombre);
  @override
  List<Object?> get props => [nombre];
}

class MessagerieError extends MessagerieState {
  final String message;
  MessagerieError(this.message);
  @override
  List<Object?> get props => [message];
}

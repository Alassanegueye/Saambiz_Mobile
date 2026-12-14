import 'package:dartz/dartz.dart';

import '../../../../core/errors/failure.dart';
import '../datasources/messagerie_remote_datasource.dart';
import '../models/message_model.dart';
import '../../presentation/filtres_conversations.dart';
import '../../../../core/errors/message_erreur.dart';

/// Repository messagerie, try/catch → Either<Failure, T> au-dessus du datasource.
class MessagerieRepository {
  final MessagerieRemoteDataSource remote;
  MessagerieRepository(this.remote);

  String _msg(Object e) => messageErreurReseau(e);

  Future<Either<Failure, MessageModel>> envoyerMessage({
    required String destinataireId,
    required String contenu,
  }) async {
    try {
      return Right(
        await remote.envoyerMessage(
          destinataireId: destinataireId,
          contenu: contenu,
        ),
      );
    } catch (e) {
      return Left(ServerFailure(errorMessage: _msg(e)));
    }
  }

  Future<Either<Failure, PageConversations>> conversations({
    int page = 1,
    FiltresConversations filtres = const FiltresConversations(),
  }) async {
    try {
      return Right(await remote.conversations(page: page, filtres: filtres));
    } catch (e) {
      return Left(ServerFailure(errorMessage: _msg(e)));
    }
  }

  Future<Either<Failure, List<MessageModel>>> historique(String userId) async {
    try {
      return Right(await remote.historique(userId));
    } catch (e) {
      return Left(ServerFailure(errorMessage: _msg(e)));
    }
  }

  Future<Either<Failure, void>> marquerLu(String messageId) async {
    try {
      await remote.marquerLu(messageId);
      return const Right(null);
    } catch (e) {
      return Left(ServerFailure(errorMessage: _msg(e)));
    }
  }

  Future<Either<Failure, int>> nombreNonLus() async {
    try {
      return Right(await remote.nombreNonLus());
    } catch (e) {
      return Left(ServerFailure(errorMessage: _msg(e)));
    }
  }
}

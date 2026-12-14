import 'dart:async';

import 'package:socket_io_client/socket_io_client.dart' as io;

import '../config/env.dart';

import '../utils/app_logger.dart';
import 'token_service.dart';

/// Wrapper autour de socket_io_client pour la messagerie et les notifications
/// temps réel. Se (re)connecte/déconnecte automatiquement en suivant le
/// `Stream<bool>` d'authentification exposé par [TokenService].
/// Ouvre un socket. Remplaçable en test : `io.io` touche le réseau.
typedef OuvrirSocket =
    io.Socket Function(String origine, Map<String, dynamic> options);

class SocketService {
  final TokenService tokenService;

  final OuvrirSocket _ouvrirSocket;

  io.Socket? _socket;
  StreamSubscription<bool>? _authSub;

  /// Numéro de la connexion en cours.
  ///
  /// `_connect` lit le jeton de façon ASYNCHRONE, et le flux
  /// d'authentification n'attend pas qu'elle finisse : une déconnexion — ou
  /// une seconde connexion — arrivée pendant cette lecture laissait le
  /// socket déjà lancé s'ouvrir quand même, avec le jeton d'AVANT. Il
  /// continuait alors de déverser messages et notifications de l'ancien
  /// compte dans les flux que les écrans du nouveau écoutent.
  ///
  /// Chaque fermeture et chaque ouverture incrémente ce numéro. Une
  /// connexion dont le numéro a changé pendant qu'elle travaillait se sait
  /// caduque, et se referme sans jamais être branchée.
  int _generation = 0;

  final StreamController<Map<String, dynamic>> _onNewMessageCtrl =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _onNewNotificationCtrl =
      StreamController<Map<String, dynamic>>.broadcast();
  final StreamController<Map<String, dynamic>> _onCommandeChangeeCtrl =
      StreamController<Map<String, dynamic>>.broadcast();

  SocketService({required this.tokenService, OuvrirSocket? ouvrirSocket})
    : _ouvrirSocket = ouvrirSocket ?? _ouvrirSocketReel {
    _authSub = tokenService.authChanges.listen(_onAuthChanged);
    // Se connecter immédiatement si déjà authentifié au démarrage.
    tokenService.isAuthenticated.then((authenticated) {
      if (authenticated) _onAuthChanged(true);
    });
  }

  /// Flux des nouveaux messages reçus (événement socket `message:new`).
  Stream<Map<String, dynamic>> get onNewMessage => _onNewMessageCtrl.stream;

  /// Flux des nouvelles notifications reçues (événement socket `notification:new`).
  Stream<Map<String, dynamic>> get onNewNotification =>
      _onNewNotificationCtrl.stream;

  /// Une commande a changé d'état, quel que soit l'auteur du changement
  /// (événement socket `commande:statut`).
  ///
  /// Le serveur l'envoie à l'acheteur ET au vendeur, avec le strict
  /// nécessaire : `{id, statut, statutPaiement}`. Les écrans concernés s'en
  /// servent pour se relire — sans ça, le tableau de bord du vendeur et la
  /// fiche de l'acheteur afficheraient deux statuts différents pour la même
  /// commande, chacun figé sur ce qu'il a lu en arrivant.
  Stream<Map<String, dynamic>> get onCommandeChangee =>
      _onCommandeChangeeCtrl.stream;

  Future<void> _onAuthChanged(bool authenticated) async {
    if (authenticated) {
      await _connect();
    } else {
      _disconnect();
    }
  }

  /// Origine du serveur socket.io (racine, sans le suffixe de chemin de l'API).
  String _socketOrigin() {
    // Même adresse que le client HTTP, et par la même source : `Env` arbitre
    // une fois pour toutes. Lire la configuration en direct ici ferait viser à
    // ce service un serveur différent de celui des appels API.
    final baseUrl = Env.apiBaseUrlEffective.trim();
    final uri = Uri.tryParse(baseUrl);
    if (uri == null || !uri.hasAuthority) return baseUrl;
    // Schéma et hôte seuls : un « ? » vide en fin d'adresse faisait planter
    // la lecture des paramètres dans socket_io_client (RangeError).
    return '${uri.scheme}://${uri.authority}';
  }

  Future<void> _connect() async {
    _disconnect();
    final generation = _generation;

    final token = await tokenService.getToken();
    // Pendant cette lecture, le compte a pu changer ou se fermer. Brancher
    // ce socket-là reviendrait à rouvrir le fil de l'ancien compte.
    if (generation != _generation) return;
    if (token == null || token.isEmpty) return;

    final origin = _socketOrigin();
    if (origin.isEmpty) return;

    final socket = _ouvrirSocket(
      origin,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .setAuth({'token': token})
          .build(),
    );

    // Dernière vérification avant de brancher quoi que ce soit : l'ouverture
    // elle-même a pu laisser passer un changement d'état.
    if (generation != _generation) {
      socket.dispose();
      return;
    }
    _socket = socket;

    socket
      ..onConnect((_) => logDebug('Socket connecté'))
      ..onDisconnect((_) => logDebug('Socket déconnecté'))
      ..onConnectError((e) => logDebug('Socket erreur connexion: $e'))
      ..onError((e) => logDebug('Socket erreur: $e'))
      ..on('message:new', (data) {
        if (data is Map) {
          _onNewMessageCtrl.add(Map<String, dynamic>.from(data));
        }
      })
      ..on('notification:new', (data) {
        if (data is Map) {
          _onNewNotificationCtrl.add(Map<String, dynamic>.from(data));
        }
      })
      ..on('commande:statut', (data) {
        if (data is Map) {
          _onCommandeChangeeCtrl.add(Map<String, dynamic>.from(data));
        }
      })
      ..connect();
  }

  void _disconnect() {
    // Avant la fermeture : toute connexion encore en vol doit se savoir
    // caduque, y compris celle qui n'a pas encore posé son socket ici.
    _generation++;
    _socket?.dispose();
    _socket = null;
  }

  static io.Socket _ouvrirSocketReel(
    String origine,
    Map<String, dynamic> options,
  ) => io.io(origine, options);

  void dispose() {
    _authSub?.cancel();
    _disconnect();
    _onNewMessageCtrl.close();
    _onNewNotificationCtrl.close();
    _onCommandeChangeeCtrl.close();
  }
}

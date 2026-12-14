import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
// `Manager` n'est pas réexporté par la façade du paquet, et il est pourtant
// nécessaire ici : voir [_ManagerFactice].
// ignore: implementation_imports
import 'package:socket_io_client/src/manager.dart' show Manager;
import 'package:saambiz/core/services/socket_service.dart';
import 'package:saambiz/core/services/token_service.dart';

/// LE FIL TEMPS RÉEL APPARTIENT AU COMPTE CONNECTÉ, ET À LUI SEUL.
///
/// Un téléphone se partage, et l'application garde plusieurs comptes. Le
/// socket porte le jeton du compte : c'est lui qui décide quelle salle le
/// serveur lui ouvre, donc quels messages et quelles notifications
/// arriveront. Si un socket ouvert avec le jeton d'Aïssatou survit à sa
/// déconnexion, l'écran du suivant reçoit ses messages en direct — sans
/// qu'aucune requête HTTP n'ait fuité quoi que ce soit.
///
/// Le service lit le jeton de façon ASYNCHRONE, et le flux
/// d'authentification n'attend pas cette lecture. Ces tests exercent les
/// entrelacements où cela se voyait.
class _TokenServiceFactice implements TokenService {
  final _auth = StreamController<bool>.broadcast();

  String? jeton;

  /// Ce qui rend la course visible : la lecture du trousseau ne répond pas
  /// tout de suite, comme sur un vrai téléphone.
  Completer<void>? lectureEnAttente;

  @override
  Stream<bool> get authChanges => _auth.stream;

  @override
  Future<bool> get isAuthenticated async => (jeton ?? '').isNotEmpty;

  @override
  Future<String?> getToken() async {
    final attente = lectureEnAttente;
    if (attente != null) await attente.future;
    return jeton;
  }

  void emettre(bool authentifie) => _auth.add(authentifie);

  Future<void> fermer() => _auth.close();

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

/// `onError` et `onReconnect` sont des extensions qui passent par le
/// gestionnaire du socket : il doit donc exister, même vide.
class _ManagerFactice implements Manager {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

/// Un socket qui n'ouvre rien : il note ce qu'on lui demande.
class _SocketFactice implements io.Socket {
  final String jeton;
  bool connecte = false;
  bool ferme = false;
  final Map<String, Function> ecoutes = {};
  final _manager = _ManagerFactice();

  _SocketFactice(this.jeton);

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final nom = invocation.memberName.toString();
    if (invocation.isGetter && nom.contains('"io"')) return _manager;
    if (nom.contains('connect') && !nom.contains('onConnect')) {
      connecte = true;
    } else if (nom.contains('dispose') || nom.contains('close')) {
      ferme = true;
      connecte = false;
    } else if (nom.contains('"on"') &&
        invocation.positionalArguments.length == 2) {
      ecoutes[invocation.positionalArguments[0] as String] =
          invocation.positionalArguments[1] as Function;
    }
    // `connect()` rend un Socket : rendre `null` ferait échouer la
    // conversion avant même d'arriver à l'assertion du test.
    return this;
  }
}

void main() {
  late _TokenServiceFactice jetons;
  late List<_SocketFactice> ouverts;
  late SocketService service;

  setUp(() {
    jetons = _TokenServiceFactice();
    ouverts = [];
    service = SocketService(
      tokenService: jetons,
      ouvrirSocket: (origine, options) {
        final auth = options['auth'] as Map?;
        final socket = _SocketFactice(auth?['token']?.toString() ?? '');
        ouverts.add(socket);
        return socket;
      },
    );
  });

  tearDown(() async {
    service.dispose();
    await jetons.fermer();
  });

  /// Les sockets encore branchés sur le serveur.
  Iterable<_SocketFactice> vivants() => ouverts.where((s) => s.connecte);

  test('le socket porte le jeton du compte connecté', () async {
    jetons.jeton = 'jeton-aissatou';
    jetons.emettre(true);
    await pumpEventQueue();

    expect(ouverts, hasLength(1));
    expect(ouverts.single.jeton, 'jeton-aissatou');
    expect(ouverts.single.connecte, isTrue);
  });

  test('changer de compte ferme le fil du précédent', () async {
    jetons.jeton = 'jeton-aissatou';
    jetons.emettre(true);
    await pumpEventQueue();

    jetons.jeton = 'jeton-moussa';
    jetons.emettre(true);
    await pumpEventQueue();

    expect(ouverts, hasLength(2));
    expect(
      ouverts.first.ferme,
      isTrue,
      reason: 'le fil d’Aïssatou est resté ouvert',
    );
    expect(vivants().map((s) => s.jeton), ['jeton-moussa']);
  });

  test(
    'une déconnexion pendant la lecture du jeton n’ouvre aucun fil',
    () async {
      // L'entrelacement qui laissait fuir : la connexion est partie, elle
      // attend le trousseau, et la déconnexion arrive avant la réponse.
      jetons.jeton = 'jeton-aissatou';
      final trousseau = Completer<void>();
      jetons.lectureEnAttente = trousseau;

      jetons.emettre(true);
      await pumpEventQueue();
      expect(
        ouverts,
        isEmpty,
        reason: 'la lecture du jeton n’a pas encore répondu',
      );

      jetons.emettre(false);
      await pumpEventQueue();

      jetons.lectureEnAttente = null;
      trousseau.complete();
      await pumpEventQueue();

      expect(
        vivants(),
        isEmpty,
        reason: 'un fil du compte déconnecté est resté branché',
      );
    },
  );

  test('deux connexions coup sur coup ne laissent qu’un seul fil', () async {
    // Le renouvellement de jeton republie l'état « authentifié ». Deux
    // renouvellements rapprochés lançaient deux connexions, dont la
    // première n'était jamais refermée : elle survivait au compte suivant.
    jetons.jeton = 'jeton-aissatou';
    final premiere = Completer<void>();
    jetons.lectureEnAttente = premiere;
    jetons.emettre(true);
    await pumpEventQueue();

    jetons.lectureEnAttente = null;
    jetons.jeton = 'jeton-aissatou-renouvele';
    jetons.emettre(true);
    await pumpEventQueue();

    premiere.complete();
    await pumpEventQueue();

    expect(vivants(), hasLength(1));
    expect(vivants().single.jeton, 'jeton-aissatou-renouvele');
  });

  test('après déconnexion, plus rien n’arrive dans les flux', () async {
    jetons.jeton = 'jeton-aissatou';
    jetons.emettre(true);
    await pumpEventQueue();

    final recues = <Map<String, dynamic>>[];
    final abonnement = service.onNewNotification.listen(recues.add);

    final socketAissatou = ouverts.single;
    jetons.jeton = null;
    jetons.emettre(false);
    await pumpEventQueue();

    expect(socketAissatou.ferme, isTrue);

    // Le serveur coupe lui aussi ce socket (couperSocketsUtilisateur). On
    // vérifie ici le versant téléphone : l'écoute a été démontée avec lui.
    expect(socketAissatou.connecte, isFalse);
    await abonnement.cancel();
    expect(recues, isEmpty);
  });
}

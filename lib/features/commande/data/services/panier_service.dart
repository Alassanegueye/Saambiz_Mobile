import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/services/portee_compte.dart';
import '../models/panier_item.dart';
import '../datasources/panier_remote_datasource.dart';

/// Service de gestion du panier local (persisté via SharedPreferences).
///
/// Le panier peut contenir les produits de plusieurs boutiques ; l'écran les
/// range par boutique. Règle métier alignée sur le backend : **une commande
/// = une boutique**. Le client coche les produits à commander, tous d'une
/// même boutique ([basculer] remplace la sélection quand il change de
/// boutique), et ne peut valider qu'avec au moins un produit coché.
///
/// [PanierVendeurDifferentException] n'est levée nulle part ; elle reste
/// déclarée pour les écrans qui l'attrapent encore.
class PanierVendeurDifferentException implements Exception {
  final String message;
  PanierVendeurDifferentException([
    this.message =
        'Votre panier contient déjà des produits d\'une autre boutique. Videz-le pour commander ailleurs.',
  ]);
  @override
  String toString() => message;
}

class PanierService extends ChangeNotifier {
  /// Préfixe de la clé ; le compte courant la complète ([PorteeCompte]).
  /// Un téléphone se partage : sans cela, le compte suivant ouvrait le
  /// panier du précédent.
  static const String cleBase = 'panier_items';

  final SharedPreferences prefs;

  /// Le panier du compte, côté serveur. Nul en mode hors ligne ou dans les
  /// tests : tout ce qui suit continue alors de fonctionner sur le seul
  /// stockage local, ce qui est le comportement d'avant.
  final PanierRemoteDataSource? distant;

  String get _key => PorteeCompte.cleDe(prefs, cleBase);

  List<PanierItem> _items = [];

  /// Lignes cochées pour la prochaine commande (clés `PanierItem.cle`),
  /// toutes du même vendeur.
  final Set<String> _selection = {};

  /// Retarde l'envoi au serveur. Changer une quantité de 1 à 5 avec le bouton
  /// « + » produit quatre enregistrements en deux secondes : sans ce délai,
  /// c'est quatre requêtes, dont trois pour des états que personne n'a vus.
  Timer? _envoiDiffere;
  static const Duration delaiEnvoi = Duration(seconds: 2);

  /// Vrai tant que personne n'est connecté : rien à synchroniser, le panier
  /// vit sur l'appareil jusqu'à la connexion.
  bool get _invite => PorteeCompte.lire(prefs) == PorteeCompte.invite;

  PanierService({required this.prefs, this.distant}) {
    _charger();
    PorteeCompte.changements.addListener(_surChangementDeCompte);
  }

  /// Changement de compte : le panier affiché devient celui du nouveau
  /// compte — vide s'il n'en avait pas.
  void _surChangementDeCompte() {
    // Un envoi programmé viserait le compte qu'on vient de quitter, avec le
    // panier de celui qu'on vient d'ouvrir. On l'annule.
    _envoiDiffere?.cancel();
    _items = [];
    _selection.clear();
    _charger();
    notifyListeners();
  }

  @override
  void dispose() {
    _envoiDiffere?.cancel();
    PorteeCompte.changements.removeListener(_surChangementDeCompte);
    super.dispose();
  }

  List<PanierItem> get items => List.unmodifiable(_items);
  int get nombreArticles => _items.fold(0, (sum, it) => sum + it.quantite);
  double get total => _items.fold(0.0, (sum, it) => sum + it.sousTotal);
  bool get estVide => _items.isEmpty;
  String? get vendeurId => _items.isEmpty ? null : _items.first.vendeurId;

  /// Les lignes du panier rangées par boutique, dans l'ordre d'ajout.
  Map<String, List<PanierItem>> get parBoutique {
    final groupes = <String, List<PanierItem>>{};
    for (final it in _items) {
      groupes.putIfAbsent(it.vendeurId, () => []).add(it);
    }
    return groupes;
  }

  // ── Sélection pour la commande ─────────────────────────────────────
  bool estSelectionne(String cle) => _selection.contains(cle);
  List<PanierItem> get selection =>
      _items.where((e) => _selection.contains(e.cle)).toList();
  bool get selectionVide => selection.isEmpty;
  int get nombreSelectionnes => selection.fold(0, (s, it) => s + it.quantite);
  double get totalSelection => selection.fold(0.0, (s, it) => s + it.sousTotal);
  String? get vendeurSelection =>
      selection.isEmpty ? null : selection.first.vendeurId;

  /// Coche ou décoche une ligne. Cocher une ligne d'une autre boutique
  /// remplace la sélection : renvoie `true` dans ce cas, pour que l'écran
  /// l'explique (une commande ne regroupe qu'une boutique).
  bool basculer(String cle) {
    final item = _items.where((e) => e.cle == cle).firstOrNull;
    if (item == null) return false;
    var changement = false;
    if (_selection.contains(cle)) {
      _selection.remove(cle);
    } else {
      final autre = vendeurSelection;
      if (autre != null && autre != item.vendeurId) {
        _selection.clear();
        changement = true;
      }
      _selection.add(cle);
    }
    notifyListeners();
    return changement;
  }

  /// Coche (ou décoche, si elle l'est déjà entièrement) toute une boutique.
  /// Renvoie `true` si une autre boutique était sélectionnée.
  bool basculerBoutique(String vendeur) {
    final lignes = _items
        .where((e) => e.vendeurId == vendeur)
        .map((e) => e.cle);
    final toutes = lignes.every(_selection.contains);
    var changement = false;
    if (toutes) {
      _selection.removeAll(lignes);
    } else {
      final autre = vendeurSelection;
      if (autre != null && autre != vendeur) {
        _selection.clear();
        changement = true;
      }
      _selection.addAll(lignes);
    }
    notifyListeners();
    return changement;
  }

  bool boutiqueEntierementSelectionnee(String vendeur) {
    final lignes = _items.where((e) => e.vendeurId == vendeur);
    return lignes.isNotEmpty && lignes.every((e) => _selection.contains(e.cle));
  }

  /// Après une commande : retire du panier les lignes commandées, garde le
  /// reste (les autres boutiques, les produits non cochés).
  Future<void> retirerSelection() async {
    _items.removeWhere((e) => _selection.contains(e.cle));
    _selection.clear();
    await _sauvegarder();
  }

  void _charger() {
    final raw = prefs.getString(_key);
    if (raw == null || raw.isEmpty) return;
    try {
      final list = jsonDecode(raw) as List;
      _items = list
          .map((e) => PanierItem.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      _items = [];
    }
  }

  Future<void> _sauvegarder() async {
    final raw = jsonEncode(_items.map((e) => e.toJson()).toList());
    await prefs.setString(_key, raw);
    notifyListeners();
    _planifierEnvoi();
  }

  // ── Synchronisation avec le compte ─────────────────────────────────
  //
  // Le téléphone reste la source d'affichage : il montre son panier tout de
  // suite, même sans réseau, et c'est lui qui impose son contenu au serveur.
  // Le serveur n'est pas un arbitre, c'est une copie — celle qu'on retrouve
  // après un changement d'appareil ou une réinstallation.
  //
  // Une seule exception : la CONNEXION, où les deux paniers se rapprochent
  // (voir [rapprocherAvecLeCompte]).

  /// Programme l'envoi du panier au compte, dans [delaiEnvoi].
  void _planifierEnvoi() {
    if (distant == null || _invite) return;
    _envoiDiffere?.cancel();
    _envoiDiffere = Timer(delaiEnvoi, _envoyer);
  }

  /// Envoie le panier au compte. N'échoue jamais bruyamment : une
  /// synchronisation ratée ne doit pas interrompre des courses. Le prochain
  /// geste du client la relancera, et le serveur reçoit alors l'état final —
  /// ce qui vaut mieux qu'une file d'états intermédiaires rejoués.
  Future<void> _envoyer() async {
    if (distant == null || _invite) return;
    try {
      await distant!.remplacer(_items);
    } catch (_) {
      // Silencieux par construction : hors ligne, jeton expiré, serveur
      // indisponible. Le panier local reste intact et fait foi.
    }
  }

  /// Envoie le panier maintenant, sans attendre le délai.
  ///
  /// À appeler quand l'application passe en arrière-plan : le minuteur ne
  /// survivrait pas forcément à la mise en veille, et le dernier geste du
  /// client serait perdu pour le compte.
  Future<void> envoyerMaintenant() async {
    _envoiDiffere?.cancel();
    await _envoyer();
  }

  /// À la connexion : rapproche le panier de l'appareil et celui du compte.
  ///
  /// Le serveur garde la plus grande quantité de chaque ligne — jamais la
  /// somme, qui gonflerait le panier à chaque reconnexion. Le résultat
  /// remplace le panier local, puisqu'il contient les deux.
  ///
  /// Rend `true` si le rapprochement a eu lieu. En cas d'échec, le panier de
  /// l'appareil reste tel quel : le client ne perd rien.
  Future<bool> rapprocherAvecLeCompte() async {
    if (distant == null || _invite) return false;
    _envoiDiffere?.cancel();
    try {
      final fusionnes = await distant!.fusionner(_items);
      _items = fusionnes;
      // La sélection désigne des lignes par leur clé : celles qui n'existent
      // plus après le rapprochement doivent en sortir, sans quoi l'écran
      // compterait des articles absents.
      final cles = _items.map((e) => e.cle).toSet();
      _selection.removeWhere((c) => !cles.contains(c));
      await _sauvegarderSansEnvoi();
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Écrit le panier sur l'appareil sans le renvoyer au serveur : il en
  /// vient. Sans cela, le rapprochement déclencherait un envoi qui
  /// réécrirait ce que le serveur venait de rendre.
  Future<void> _sauvegarderSansEnvoi() async {
    final raw = jsonEncode(_items.map((e) => e.toJson()).toList());
    await prefs.setString(_key, raw);
    notifyListeners();
  }

  /// Ajoute un produit. Si déjà présent, incrémente la quantité.
  Future<void> ajouter(PanierItem item) async {
    final index = _items.indexWhere((e) => e.cle == item.cle);
    if (index >= 0) {
      _items[index].quantite += item.quantite;
    } else {
      _items.add(item);
    }
    await _sauvegarder();
  }

  /// [cle] : `PanierItem.cle` (produit + options choisies).
  Future<void> changerQuantite(String cle, int quantite) async {
    final index = _items.indexWhere((e) => e.cle == cle);
    if (index < 0) return;
    if (quantite <= 0) {
      _selection.remove(_items[index].cle);
      _items.removeAt(index);
    } else {
      _items[index].quantite = quantite;
    }
    await _sauvegarder();
  }

  Future<void> retirer(String cle) async {
    _selection.remove(cle);
    _items.removeWhere((e) => e.cle == cle);
    await _sauvegarder();
  }

  Future<void> vider() async {
    _items = [];
    _selection.clear();
    await prefs.remove(_key);
    notifyListeners();
    // Vider ici doit vider là-bas : sinon le panier réapparaît au prochain
    // changement d'appareil, ce qui est exactement le contraire du but.
    _planifierEnvoi();
  }

  /// Les lignes COCHÉES, en payload `items` pour l'API de création de
  /// commande : une seule boutique, au moins un produit.
  List<Map<String, dynamic>> toApiItems() {
    return selection
        .map(
          (e) => {
            'produitId': e.produitId,
            'quantite': e.quantite,
            if (e.options.isNotEmpty) 'options': e.options,
          },
        )
        .toList();
  }
}

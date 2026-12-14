/// Les frais de livraison d'un vendeur, tels que le serveur les rend.
///
/// Le montant est un entier de francs CFA : le serveur le borne et refuse
/// les centimes (`fraisLivraison.validation.js`). Il arrive parfois en
/// chaîne — une colonne DECIMAL sérialisée — d'où la lecture tolérante.
class FraisLivraisonModel {
  final String id;
  final int montant;

  const FraisLivraisonModel({required this.id, required this.montant});

  factory FraisLivraisonModel.fromJson(Map<String, dynamic> json) {
    final brut = json['montant'];
    final montant = brut is num
        ? brut.round()
        : int.tryParse('$brut'.split('.').first) ?? 0;
    return FraisLivraisonModel(
      id: (json['id'] ?? '').toString(),
      montant: montant,
    );
  }
}

/// Ce que le vendeur a enregistré, et ce que le serveur en dit.
///
/// [frais] vaut `null` quand aucun tarif n'existe — et ce n'est pas la même
/// chose qu'un tarif à zéro, qui est une livraison offerte. L'écran en tire
/// deux affichages différents : « Ajouter » d'un côté, le montant et
/// « Modifier » de l'autre.
///
/// [message] vient du serveur, jamais de l'application : lui seul sait ce
/// qu'il advient d'une commande sans tarif, et lui seul se corrige d'un coup
/// pour tous les téléphones déjà installés.
class EtatFraisLivraison {
  final FraisLivraisonModel? frais;
  final String? message;

  const EtatFraisLivraison({this.frais, this.message});

  bool get defini => frais != null;

  factory EtatFraisLivraison.fromJson(Map<String, dynamic> json) {
    final brut = json['fraisLivraison'];
    final message = (json['message'] ?? '').toString().trim();
    return EtatFraisLivraison(
      frais: brut is Map<String, dynamic>
          ? FraisLivraisonModel.fromJson(brut)
          : null,
      message: message.isEmpty ? null : message,
    );
  }
}

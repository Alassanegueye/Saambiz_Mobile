/// Un bandeau écrit par le serveur : le titre en gras, la phrase en dessous.
///
/// L'application ne compose plus ces phrases. Elle les affiche telles quelles.
/// C'est le serveur qui sait ce qu'il y a à dire — le rôle du compte, le nom
/// de la boutique, la toute première connexion — et c'est lui qui se déploie
/// d'un coup pour tout le monde, alors qu'une retouche de formulation écrite
/// dans l'application attendrait que chaque téléphone se mette à jour.
class MessageServeur {
  final String titre;
  final String message;

  const MessageServeur({required this.titre, required this.message});

  /// `null` quand le serveur n'a rien envoyé — champ absent (serveur plus
  /// ancien que l'application), bloc vide ou mal formé. Rien n'est inventé
  /// pour le remplacer : l'appelant n'affiche alors aucun bandeau.
  static MessageServeur? depuisJson(dynamic brut) {
    if (brut is! Map) return null;
    final titre = (brut['titre'] ?? '').toString().trim();
    final message = (brut['message'] ?? '').toString().trim();
    if (message.isEmpty) return null;
    return MessageServeur(titre: titre, message: message);
  }

  @override
  String toString() => 'MessageServeur($titre / $message)';

  @override
  bool operator ==(Object other) =>
      other is MessageServeur &&
      other.titre == titre &&
      other.message == message;

  @override
  int get hashCode => Object.hash(titre, message);
}

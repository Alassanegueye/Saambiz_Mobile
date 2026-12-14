import '../../../../core/models/message_serveur.dart';
import 'user.dart';

/// Ce que le serveur renvoie quand une session s'ouvre : la personne
/// connectée, et le bandeau d'arrivée qu'il a composé pour elle.
///
/// La connexion ne rapportait que l'utilisateur, et l'écran écrivait
/// « Bienvenue Balla ! » de lui-même. Le message voyage maintenant avec la
/// session jusqu'à l'écran, qui n'a plus qu'à l'afficher.
class SessionOuverte {
  final User user;

  /// `null` si le serveur n'a rien envoyé : aucun bandeau n'est alors
  /// affiché, et surtout aucun n'est inventé ici.
  final MessageServeur? accueil;

  const SessionOuverte({required this.user, this.accueil});
}

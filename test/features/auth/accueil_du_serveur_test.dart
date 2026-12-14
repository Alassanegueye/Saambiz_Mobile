import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/core/models/message_serveur.dart';
import 'package:saambiz/features/auth/data/models/user_model.dart';

/// Le bandeau affiché après une connexion est écrit par le serveur.
///
/// Ce qui compte ici : la réponse de connexion le transporte jusqu'à
/// l'application, et quand le serveur n'a rien envoyé, l'application ne
/// fabrique pas de phrase à sa place — elle n'affiche rien.
void main() {
  Map<String, dynamic> reponse({Object? accueil}) => {
    'token': 'jeton',
    'refreshToken': 'refresh',
    'utilisateur': {
      'id': '1',
      'nom': 'GUEYE',
      'prenom': 'Balla',
      'email': 'balla@exemple.com',
      'role': 'Acheteur',
    },
    if (accueil != null) 'accueil': accueil,
  };

  test('la phrase du serveur arrive telle quelle dans la réponse', () {
    final modele = AuthResponseModel.fromJson(
      reponse(
        accueil: {
          'titre': 'Connexion réussie',
          'message':
              'Bonjour Balla, vos favoris, votre panier et vos commandes '
              'vous suivent ici.',
        },
      ),
    );

    expect(modele.accueil?.titre, 'Connexion réussie');
    expect(
      modele.accueil?.message,
      'Bonjour Balla, vos favoris, votre panier et vos commandes vous suivent ici.',
    );
  });

  test('serveur muet : rien n\'est inventé côté application', () {
    expect(AuthResponseModel.fromJson(reponse()).accueil, isNull);
    expect(MessageServeur.depuisJson(null), isNull);
    expect(MessageServeur.depuisJson('Connexion réussie'), isNull);
    expect(MessageServeur.depuisJson({'titre': 'Connexion réussie'}), isNull);
    expect(MessageServeur.depuisJson({'message': '   '}), isNull);
  });

  test('un titre manquant ne fait pas perdre la phrase', () {
    final message = MessageServeur.depuisJson({'message': 'Bonjour Balla.'});
    expect(message?.message, 'Bonjour Balla.');
    expect(message?.titre, isEmpty);
  });
}

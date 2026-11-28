import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/features/auth/data/models/user_model.dart';
import 'package:saambiz/features/auth/presentation/bloc/auth_event.dart';
import 'package:saambiz/features/compte/data/models/compte_model.dart';
import 'package:saambiz/features/home/domain/entities/user.dart' as home;

/// Le mot de passe ne doit traverser l'application que dans un seul sens.
///
/// Il monte : l'écran de connexion le met dans un événement, le datasource le
/// met dans le corps de la requête, et c'est tout. Il ne doit JAMAIS
/// redescendre ni être réécrit.
///
/// Or il l'était, en trois endroits :
///
///  1. `UserModel.fromJson` et `CompteModel.fromJson` LISAIENT
///     `json['mot_de_passe']` dans la réponse du serveur. Le backend ne
///     l'envoie pas — `formatUser` ne l'expose pas —, donc rien ne fuyait.
///     Mais la lecture était là, prête à recueillir le champ le jour où une
///     requête mal filtrée côté serveur le renverrait, et l'application
///     l'aurait alors porté en mémoire sans que personne ne l'ait voulu.
///
///  2. `toJson()` le RÉÉCRIVAIT, dans les deux entités `User`. Toute
///     sérialisation d'un utilisateur — vers un stockage, un journal, une
///     requête — emportait le champ avec elle.
///
///  3. `LoginRequested.props` le contenait. `Equatable` construit son
///     `toString()` à partir des `props` quand `stringify` est actif, et il
///     l'est en débogage : le mot de passe en clair apparaissait dans la
///     représentation textuelle de l'événement, donc partout où un événement
///     se retrouve imprimé.
///
/// Le champ lui-même reste sur l'entité : l'écran de connexion s'en sert pour
/// porter la saisie jusqu'au datasource. Ce sont les trois chemins de SORTIE
/// qui sont fermés.
void main() {
  const motDePasse = 'MotDePasseReel2026!';

  group('Le serveur ne peut plus le faire redescendre', () {
    test('UserModel.fromJson ne retient pas un mot de passe renvoyé', () {
      final user = UserModel.fromJson(const {
        'id': 'u-1',
        'nom': 'GUEYE',
        'prenom': 'Alassane',
        'email': 'alassane@exemple.sn',
        'telephone': '+221770000001',
        'role': 'Vendeur',
        // Le serveur ne l'envoie pas. S'il l'envoyait, il ne doit pas être
        // recueilli pour autant.
        'mot_de_passe': motDePasse,
      });

      expect(user.mot_de_passe, isEmpty);
      expect(user.mot_de_passe, isNot(contains('MotDePasse')));
      // Le reste de l'identité est bien lu : on ferme un chemin, on ne casse
      // pas la lecture.
      expect(user.id, 'u-1');
      expect(user.nom, 'GUEYE');
      expect(user.role, 'Vendeur');
    });

    test('CompteModel.fromJson ne retient pas un mot de passe renvoyé', () {
      final compte = CompteModel.fromJson(const {
        'utilisateur': {
          'id': 'u-2',
          'nom': 'DIOP',
          'prenom': 'Aïssatou',
          'email': 'aissatou@exemple.sn',
          'telephone': '+221770000002',
          'role': 'Acheteur',
          'mot_de_passe': motDePasse,
        },
      });

      expect(compte.mot_de_passe, isEmpty);
      expect(compte.prenom, 'Aïssatou');
      expect(compte.role, 'Acheteur');
    });
  });

  group('Aucune sérialisation ne le réécrit', () {
    test('User.toJson() de la feature auth ne porte pas le champ', () {
      final user = UserModel.fromJson(const {
        'id': 'u-3',
        'nom': 'FALL',
        'prenom': 'Ousmane',
        'email': 'ousmane@exemple.sn',
        'telephone': '+221770000003',
        'role': 'Acheteur',
      });

      final json = user.toJson();
      expect(json.containsKey('mot_de_passe'), isFalse);
      expect(json.toString(), isNot(contains('MotDePasse')));
      // Et il reste sérialisable pour ce dont on a besoin.
      expect(json['id'], 'u-3');
      expect(json['email'], 'ousmane@exemple.sn');
    });

    test('User.toJson() de la feature home ne porte pas le champ', () {
      // Deuxième entité `User`, celle de la feature `home`. Elle excluait
      // déjà le mot de passe de ses `props` mais le réécrivait dans son JSON.
      const user = home.User(
        id: 'u-4',
        nom: 'NDIAYE',
        prenom: 'Fatou',
        mot_de_passe: motDePasse,
        email: 'fatou@exemple.sn',
        adresse: 'Dakar',
        telephone: '+221770000004',
      );

      final json = user.toJson();
      expect(json.containsKey('mot_de_passe'), isFalse);
      expect(json.toString(), isNot(contains('MotDePasseReel')));
    });
  });

  group('Il n’apparaît plus dans le texte d’un événement', () {
    test('LoginRequested.toString() ne montre pas le mot de passe', () {
      // `Equatable` construit son `toString()` depuis les `props`, et
      // `stringify` est actif en débogage — donc pendant les tests, et dans
      // toute trace de développement.
      const event = LoginRequested(
        email: 'alassane@exemple.sn',
        mot_de_passe: motDePasse,
      );

      expect(event.toString(), isNot(contains(motDePasse)));
      expect(event.toString(), isNot(contains('MotDePasse')));
    });

    test('l’identifiant reste comparable, lui', () {
      // Retirer le mot de passe des `props` change l'égalité. Rien dans
      // l'application ne compare deux demandes de connexion — aucun
      // `transformer`, aucun `distinct()` sur ce bloc —, et l'identifiant
      // doit rester ce qui distingue deux demandes.
      const a = LoginRequested(email: 'a@exemple.sn', mot_de_passe: 'x');
      const b = LoginRequested(email: 'b@exemple.sn', mot_de_passe: 'x');
      expect(a, isNot(b));
    });
  });
}

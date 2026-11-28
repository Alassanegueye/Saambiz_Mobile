import 'package:dio/dio.dart';
import '../models/user_model.dart';
import 'connexion_sociale_source.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import '../../../../core/utils/app_logger.dart';
import '../../../../core/utils/journal_sensible.dart';

/// Connexion uniquement.
///
/// L'inscription a son propre parcours, `SignupRemoteDataSource`, parce
/// qu'elle se fait en deux temps : l'adresse est vérifiée par code AVANT que
/// le compte n'existe. Une seconde implémentation ici signifierait deux
/// comportements à tenir alignés, et une mise en production où l'on ne sait
/// plus lequel est joué.
abstract class AuthRemoteDataSource {
  Future<AuthResponseModel> login(String identifiant, String motDePasse);

  /// Connexion Google / Apple : le serveur vérifie le jeton du fournisseur.
  Future<AuthResponseModel> connexionSociale(IdentiteSociale identite);
}

class AuthRemoteDataSourceImpl implements AuthRemoteDataSource {
  final Dio dio;
  final String _loginPath;

  AuthRemoteDataSourceImpl({required this.dio})
    : _loginPath = _normalisePath(
        dotenv.get('AUTH_LOGIN_PATH', fallback: '/auth/login'),
      );

  static String _normalisePath(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      throw StateError('AUTH_LOGIN_PATH ne peut pas être vide.');
    }
    return trimmed.startsWith('/') ? trimmed : '/$trimmed';
  }

  @override
  Future<AuthResponseModel> login(String identifiant, String motDePasse) async {
    try {
      final isEmail = RegExp(r'\S+@\S+\.\S+').hasMatch(identifiant);

      final Map<String, dynamic> data;

      if (isEmail) {
        data = {'email': identifiant, 'mot_de_passe': motDePasse};
      } else {
        data = {'telephone': identifiant, 'mot_de_passe': motDePasse};
      }

      // MASQUÉ. Ce corps porte le mot de passe en clair : c'est la seule
      // requête de l'application qui le transporte. La trace était écrite à la
      // main ici, donc hors de l'intercepteur HTTP, et le masquage que celui-ci
      // applique ne la couvrait pas. Elle se tait en version publiée, mais le
      // mot de passe réel d'un compte de production se lisait dans
      // `adb logcat`, la console Xcode, un partage d'écran ou les traces d'une
      // intégration continue.
      logDebug('connexion : ${masquerDonneesSensibles(data)}');

      final response = await dio.post(_loginPath, data: data);

      return AuthResponseModel.fromJson(response.data);
    } on DioException catch (e) {
      logDebug(
        'connexion refusée : ${e.response?.statusCode} '
        '${masquerDonneesSensibles(e.response?.data)}',
      );
      rethrow;
    }
  }

  @override
  Future<AuthResponseModel> connexionSociale(IdentiteSociale identite) async {
    final response = await dio.post('/auth/social', data: identite.toJson());
    return AuthResponseModel.fromJson(response.data);
  }
}

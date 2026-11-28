import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/app_logger.dart';
import 'portee_compte.dart';

/// Reprise des données déjà écrites sur les téléphones par une version
/// antérieure de l'application.
///
/// L'application est publiée : des milliers d'appareils portent des jetons de
/// session, un panier et des favoris écrits par la version 1.0.0+12. Changer
/// un emplacement ou une clé sans les reprendre déconnecterait le parc ou
/// ferait disparaître des paniers. Chaque migration lit donc l'ancien
/// emplacement, recopie, et n'efface qu'ensuite — jamais l'inverse.
///
/// Exécutée une fois par appareil, au démarrage, avant que quoi que ce soit
/// ne lise ces données. En cas d'échec partiel, le marqueur de version n'est
/// pas posé : la migration est retentée au démarrage suivant, et chaque étape
/// est écrite pour supporter d'être rejouée.
class MigrationStockage {
  MigrationStockage({required this.prefs, required this.stockage});

  final SharedPreferences prefs;
  final FlutterSecureStorage stockage;

  static const String cleVersion = 'saambiz.stockage.version';

  /// À incrémenter en ajoutant une migration.
  static const int versionCourante = 1;

  /// Les clés du stockage sécurisé, à re-sceller (voir [_resceller]).
  static const List<String> clesSecurisees = [
    'jwt_token',
    'refresh_token',
    'user_id',
    'comptes_memorises',
  ];

  /// Les copies locales qui étaient globales et deviennent propres au compte.
  static const List<String> clesACloisonner = [
    'panier_items',
    'saambiz.favoris.produits',
  ];

  Future<void> executer() async {
    if ((prefs.getInt(cleVersion) ?? 0) >= versionCourante) return;
    final resceller = await _resceller();
    final adopter = await _adopterCopiesLocales();
    if (resceller && adopter) {
      await prefs.setInt(cleVersion, versionCourante);
    }
  }

  /// Réapplique aux éléments déjà écrits les options du trousseau courantes.
  ///
  /// Le trousseau iOS attache à chaque élément son accessibilité, fixée à
  /// l'écriture. Les versions précédentes écrivaient avec `first_unlock`
  /// (`kSecAttrAccessibleAfterFirstUnlock`), **sans** `ThisDeviceOnly` : ces
  /// éléments partent dans une sauvegarde iTunes/Finder chiffrée et dans le
  /// trousseau iCloud, et **se restaurent sur un autre iPhone**. Qui obtient
  /// une sauvegarde et son mot de passe entre dans le compte — jusqu'à cinq,
  /// puisque `comptes_memorises` porte les jetons de tous les comptes
  /// proposés sur l'écran de choix.
  ///
  /// Changer l'option ne suffit pas : dans le greffon, la **lecture** ne
  /// porte pas l'attribut d'accessibilité (elle retrouve donc l'élément quelle
  /// qu'elle soit — aucune donnée n'est perdue), mais seule une **écriture**
  /// le refait. Sans ce passage, un vendeur qui met à jour l'application sans
  /// se reconnecter garderait indéfiniment des jetons exportables.
  ///
  /// Chaque élément est donc réécrit à l'identique, une fois. Rien n'est
  /// supprimé : si l'écriture échoue, l'ancienne valeur reste lisible et la
  /// migration est retentée au démarrage suivant. Sans effet sur Android, où
  /// l'accessibilité n'existe pas.
  Future<bool> _resceller() async {
    var complet = true;
    for (final cle in clesSecurisees) {
      try {
        final valeur = await stockage.read(key: cle);
        if (valeur == null || valeur.isEmpty) continue;
        await stockage.write(key: cle, value: valeur);
      } catch (e) {
        logErreur('re-scellement de « $cle » impossible', e);
        complet = false;
      }
    }
    return complet;
  }

  /// Attribue au compte connecté les copies locales écrites sous une clé
  /// globale.
  ///
  /// `panier_items` et `saambiz.favoris.produits` ne distinguaient pas les
  /// comptes. Elles deviennent propres à chacun ([PorteeCompte]) — et ce qui
  /// est déjà sur l'appareil appartient à celui qui est connecté maintenant,
  /// ou à la portée « invité » si personne ne l'est. Sans cette reprise, le
  /// panier et les favoris de tout le parc disparaîtraient à la mise à jour.
  Future<bool> _adopterCopiesLocales() async {
    try {
      final idCompte = await stockage.read(key: 'user_id');
      await PorteeCompte.definir(prefs, idCompte);
      final portee = PorteeCompte.lire(prefs);
      for (final base in clesACloisonner) {
        final ancienne = prefs.getString(base);
        if (ancienne == null) continue;
        // Une migration interrompue puis reprise ne doit pas écraser une
        // copie déjà cloisonnée, qui est la plus récente des deux.
        if (prefs.getString('$base.$portee') == null) {
          await prefs.setString('$base.$portee', ancienne);
        }
        await prefs.remove(base);
      }
      return true;
    } catch (e) {
      logErreur('reprise des copies locales impossible', e);
      return false;
    }
  }
}

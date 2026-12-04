/// Informations publiques de l'application.
///
/// La version reprend celle du pubspec (à mettre à jour ensemble).
///
/// Les coordonnées du service client étaient surchargeables depuis le `.env`,
/// qui n'existe plus en asset. Aucun `.env` du dépôt ne les a jamais portées :
/// les trois valeurs tombaient toujours sur les constantes ci-dessous, et c'est
/// donc le comportement d'aujourd'hui qui est écrit ici, sans la mécanique.
/// Ce sont des coordonnées publiques, les mêmes que sur saambiz.com.
class InfosApp {
  InfosApp._();

  static const String nom = 'SaamBiz';
  static const String version = '1.0.0';
  static const String site = 'https://www.saambiz.com';

  /// Fiche Play Store (identifiant Android de l'application).
  static const String lienPlayStore =
      'https://play.google.com/store/apps/details?id=com.saambiz.app';

  /// Numéro WhatsApp du service client, au format international (221…).
  static const String supportWhatsapp = '221775929390';
  static const String supportEmail = 'contact@saambiz.com';
  static const String supportTelephone = '+221775929390';
}

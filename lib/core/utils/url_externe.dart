import 'package:url_launcher/url_launcher.dart';

/// Ouverture d'URL externes, limitée à quelques schémas sûrs : une URL venue
/// du serveur ne doit pas pouvoir ouvrir n'importe quelle application.
///
/// ## Pourquoi tout passe par ici
///
/// Plusieurs adresses ouvertes par l'application ne viennent pas de son code :
/// le site de la boutique arrive dans la fiche boutique, l'adresse WhatsApp du
/// vendeur arrive d'un appel au backend, et l'adresse de paiement est relayée
/// depuis la réponse d'Orange Money — un TIERS.
///
/// `launchUrl` ouvre ce qu'on lui donne. Un `intent://…#Intent;…;end` renvoyé
/// à la place d'une adresse de paiement fait ouvrir ce lien profond dans une
/// autre application installée, avec les paramètres choisis par celui qui l'a
/// émis ; un `file:///…` fait ouvrir un fichier local. Sept appels ouvraient
/// directement, dont deux sans la moindre vérification et cinq sur le seul
/// `uri.hasScheme` — qui est vrai pour `intent:` comme pour `https:`.
///
/// `url_externe_test.dart` interdit désormais tout appel direct à `launchUrl`
/// ailleurs dans `lib/`, et tout import direct de `url_launcher` : c'est le
/// seul moyen que cette porte reste la seule.
class UrlExterne {
  UrlExterne._();

  /// `http` y reste volontairement : le retirer casserait des liens légitimes
  /// en clair, ce qui sort du cadre « ne casse pas l'existant ». La décision
  /// est assumée, pas oubliée.
  static const Set<String> _autorises = {
    'https',
    'http',
    'whatsapp',
    'tel',
    'mailto',
  };

  /// Vrai si [url] porte un schéma que l'application accepte d'ouvrir.
  ///
  /// Exposée pour que la décision se teste SANS atteindre le système : sans
  /// plugin, [lancer] rend `false` qu'il ait refusé l'adresse ou qu'il n'ait
  /// pas pu l'ouvrir, et les deux cas ne se distingueraient plus.
  static bool schemeAutorise(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !uri.hasScheme) return false;
    return _autorises.contains(uri.scheme.toLowerCase());
  }

  /// Ouvre [url] dans l'application du système, si son schéma est autorisé.
  ///
  /// Rend `false` quand l'adresse est refusée, quand rien ne sait l'ouvrir, et
  /// quand l'ouverture lève : l'appelant n'a qu'un seul cas à traiter, et tous
  /// les appelants disent déjà quoi faire dans ce cas.
  static Future<bool> lancer(String url) async {
    if (!schemeAutorise(url)) return false;
    try {
      return await launchUrl(
        Uri.parse(url.trim()),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      return false;
    }
  }
}

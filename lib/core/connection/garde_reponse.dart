import 'package:dio/dio.dart';

/// Ce que le serveur a renvoyé là où l'application attendait du JSON.
///
/// Porté par `DioException.error` afin que [messageErreurReseau] puisse en
/// parler à l'utilisateur sans deviner.
class ReponseInattendue {
  /// Le `Content-Type` annoncé, ou null s'il n'y en avait pas.
  final String? typeRecu;

  /// Vrai quand le corps ressemble à une page web : le signe d'un portail
  /// wifi captif, ou d'une page d'erreur de Nginx servie à la place de l'API.
  final bool ressembleAUnePageWeb;

  const ReponseInattendue({this.typeRecu, this.ressembleAUnePageWeb = false});

  @override
  String toString() =>
      'ReponseInattendue(typeRecu: $typeRecu, '
      'ressembleAUnePageWeb: $ressembleAUnePageWeb)';
}

/// Refuse une réponse qui n'est pas du JSON, AVANT que le datasource ne la
/// convertisse.
///
/// ## Le défaut que ceci ferme
///
/// Les datasources lisent la réponse par un transtypage direct :
/// `res.data as Map<String, dynamic>`, `(res.data as Map)['produits']`. Tant
/// que le serveur répond ce qu'on attend, tout va bien. Dès qu'il répond autre
/// chose, ce transtypage lève un `TypeError` — et Dio N'ENCAPSULE PAS les
/// `TypeError` : ils ne deviennent jamais une `DioException`, donc
/// [messageErreurReseau] ne les voit pas. Les repositories les rattrapent dans
/// un `catch (e)` large et l'utilisateur lit « Une erreur inattendue s'est
/// produite », qui ne dit ni quoi faire ni à qui la faute.
///
/// Mesuré sur sept formes de réponse : cinq produisaient un `TypeError` nu
/// (tableau à la place d'un objet, corps vide avec un 200, HTML, un nombre là
/// où un texte est attendu, une chaîne à la place d'un objet imbriqué).
///
/// Le cas concret, et il est fréquent au Sénégal comme ailleurs : un **portail
/// wifi captif** — hôtel, aéroport, cybercafé — intercepte l'appel et renvoie
/// sa page de connexion en HTTP 200. L'application annonçait « une erreur
/// inattendue » là où il fallait lire « votre réseau demande une connexion ».
///
/// ## Ce que cette garde ne fait pas
///
/// Elle ne vérifie pas la FORME attendue par chaque route — seul le datasource
/// sait s'il attend un objet ou un tableau. Pour cela, voir [objetJson] et
/// [listeJson], à employer à la place d'un transtypage sec.
class GardeReponse extends Interceptor {
  /// Posez `extra[cleDesactiver] = true` pour une route qui ne répond pas du
  /// JSON. Aucune n'est dans ce cas aujourd'hui : le seul téléchargement
  /// binaire de l'application (l'image d'une notification) passe par son
  /// propre client.
  static const String cleDesactiver = 'sansGardeJson';

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    final reponse = response;
    if (reponse.requestOptions.extra[cleDesactiver] == true ||
        reponse.requestOptions.responseType != ResponseType.json) {
      return handler.next(reponse);
    }

    final type = reponse.headers.value(Headers.contentTypeHeader);
    final corps = reponse.data;

    // Un corps déjà converti en Map ou en List est du JSON, quoi qu'annonce
    // l'en-tête : Dio ne l'aurait pas converti autrement. On ne bloque que ce
    // qui est resté une chaîne, ou ce qui s'annonce explicitement autrement.
    if (corps is Map || corps is List) return handler.next(reponse);

    final annonceJson = type != null && type.toLowerCase().contains('json');
    final ressembleHtml =
        corps is String &&
        RegExp(
          r'^\s*(<!doctype|<html|<head|<body)',
          caseSensitive: false,
        ).hasMatch(corps);

    // Un 204, ou un corps vide sur un DELETE : il n'y a rien à convertir et
    // personne n'attend rien. Ne pas transformer ça en erreur.
    final vide = corps == null || (corps is String && corps.trim().isEmpty);
    if (vide && annonceJson) return handler.next(reponse);

    if (!annonceJson || ressembleHtml || corps is String) {
      return handler.reject(
        DioException(
          requestOptions: reponse.requestOptions,
          response: reponse,
          type: DioExceptionType.badResponse,
          error: ReponseInattendue(
            typeRecu: type,
            ressembleAUnePageWeb: ressembleHtml,
          ),
          message:
              'réponse non JSON reçue de '
              '${reponse.requestOptions.path} (Content-Type: ${type ?? 'absent'})',
        ),
        true,
      );
    }

    return handler.next(reponse);
  }
}

/// L'objet JSON d'une réponse, ou une [DioException] explicite.
///
/// À employer à la place de `res.data as Map<String, dynamic>`, qui lève un
/// `TypeError` que rien ne traduit. Ici l'échec arrive sous la même forme que
/// les autres pannes réseau, donc [messageErreurReseau] le met en mots.
Map<String, dynamic> objetJson(Response<dynamic> reponse) {
  final corps = reponse.data;
  if (corps is Map) return Map<String, dynamic>.from(corps);
  throw DioException(
    requestOptions: reponse.requestOptions,
    response: reponse,
    type: DioExceptionType.badResponse,
    error: const ReponseInattendue(),
    message:
        'objet JSON attendu de ${reponse.requestOptions.path}, '
        'reçu ${corps.runtimeType}',
  );
}

/// Le tableau JSON porté par [brut], sous l'une des enveloppes du backend.
///
/// Le backend enveloppe ses listes de plusieurs façons selon la route
/// (`{ produits: [...] }`, `{ data: [...] }`, parfois le tableau nu). Rendre
/// une liste vide quand rien ne correspond masquerait un changement de contrat
/// en « aucun résultat » : l'écran s'afficherait vide, sans erreur, et
/// personne ne saurait que le serveur a changé de forme.
List<dynamic> listeJson(
  Response<dynamic> reponse,
  dynamic brut, {
  List<String> cles = const [
    'produits',
    'boutiques',
    'data',
    'content',
    'items',
    'results',
    'list',
  ],
}) {
  if (brut is List) return brut;
  if (brut is Map) {
    for (final cle in cles) {
      final valeur = brut[cle];
      if (valeur is List) return valeur;
    }
  }
  throw DioException(
    requestOptions: reponse.requestOptions,
    response: reponse,
    type: DioExceptionType.badResponse,
    error: const ReponseInattendue(),
    message:
        'tableau JSON attendu de ${reponse.requestOptions.path}, '
        'reçu ${brut.runtimeType}',
  );
}

/// L'objet JSON porté par [brut], une valeur IMBRIQUÉE de la réponse.
///
/// Pendant de [objetJson] pour `data['produit']`, `data['boutique']` et les
/// autres sous-objets : `objetJson` lit le corps entier, celle-ci lit une
/// valeur qu'on en a tirée. [chemin] ne sert qu'au message d'erreur, pour que
/// le journal dise QUELLE clé a changé de forme et non seulement que la
/// réponse est inattendue.
Map<String, dynamic> sousObjetJson(
  Response<dynamic> reponse,
  dynamic brut,
  String chemin,
) {
  if (brut is Map) return Map<String, dynamic>.from(brut);
  throw DioException(
    requestOptions: reponse.requestOptions,
    response: reponse,
    type: DioExceptionType.badResponse,
    error: const ReponseInattendue(),
    message:
        'objet JSON attendu sous « $chemin » de '
        '${reponse.requestOptions.path}, reçu ${brut.runtimeType}',
  );
}

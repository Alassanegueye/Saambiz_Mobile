/// Ce que le formulaire produit envoie comme prix en devises.
///
/// Le formulaire part en multipart : tout y arrive en chaîne de caractères.
/// Une liste d'objets doit donc être encodée en JSON, et le serveur la relit
/// ainsi (`utils/devises.js`). Si cet encodage change d'un côté sans
/// l'autre, le vendeur saisit des prix qui n'arrivent nulle part — sans
/// erreur, puisque le champ est simplement ignoré.
///
/// La distinction qui compte : **ne rien envoyer** laisse les prix en place,
/// **envoyer une liste vide** les retire. C'est ainsi qu'un vendeur qui
/// décoche la case efface ce qu'il avait saisi.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/core/constants/devises.dart';
import 'package:saambiz/features/vendeur/data/datasources/vendeur_produit_datasource.dart';

/// Retient la requête au lieu de l'envoyer, et répond ce qu'il faut pour
/// que l'appel se termine.
class _FauxServeur implements HttpClientAdapter {
  RequestOptions? vue;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    vue = options;
    return ResponseBody.fromString(
      jsonEncode({
        'success': true,
        'produit': {'id': 'p1', 'nom': 'Robe', 'prix': '18500', 'quantite': 3},
      }),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}

  /// Le champ tel qu'il part, ou `null` s'il n'est pas du voyage.
  String? champ(String nom) {
    final form = vue?.data;
    if (form is! FormData) return null;
    for (final f in form.fields) {
      if (f.key == nom) return f.value;
    }
    return null;
  }
}

void main() {
  late _FauxServeur serveur;
  late VendeurProduitDataSource ds;

  setUp(() {
    serveur = _FauxServeur();
    ds = VendeurProduitDataSource(Dio()..httpClientAdapter = serveur);
  });

  Future<void> creer({List<PrixDevise>? devises}) => ds.ajouterProduit(
    nom: 'Robe wax',
    description: 'Robe évasée',
    prix: 18500,
    quantite: 3,
    categorieId: 'c1',
    prixDevises: devises,
  );

  test('les prix en devises partent en JSON, code et montant', () async {
    await creer(
      devises: const [
        PrixDevise(devise: 'EUR', prix: 22.5, symbole: '€'),
        PrixDevise(devise: 'USD', prix: 25, symbole: '\$'),
      ],
    );

    expect(
      jsonDecode(serveur.champ('prix_devises')!),
      [
        {'devise': 'EUR', 'prix': 22.5},
        {'devise': 'USD', 'prix': 25},
      ],
      reason: 'le symbole vient du serveur, il ne remonte pas',
    );
  });

  test('une liste vide part quand même : c’est ainsi qu’on les retire', () async {
    await ds.modifierProduit(id: 'p1', nom: 'Robe', prixDevises: const []);
    expect(serveur.champ('prix_devises'), '[]');
  });

  test('sans prix en devises, le champ ne part pas du tout', () async {
    await creer();
    expect(
      serveur.champ('prix_devises'),
      isNull,
      reason: 'un champ absent laisse en place ce que le produit avait',
    );
  });

  test('le prix en francs part comme avant', () async {
    await creer(
      devises: const [PrixDevise(devise: 'EUR', prix: 22.5, symbole: '€')],
    );
    expect(serveur.champ('prix'), '18500');
  });
}

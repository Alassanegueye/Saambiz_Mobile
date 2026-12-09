import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_color.dart';
import '../../../../core/theme/police.dart';
import '../../../../core/utils/url_externe.dart';
import '../../../../core/widgets/messages.dart';
import '../../../../injection_container.dart';
import '../../data/repositories/commande_repository.dart';

/// Ouvre la facture (ou le reçu) d'une commande payée.
///
/// ## Pourquoi un bouton qui appelle, plutôt qu'un lien déjà là
///
/// Le serveur ne rend pas d'adresse permanente : il signe un lien de dix
/// minutes vers le stockage privé, au moment où on le lui demande. Garder ce
/// lien dans l'état de la commande ne servirait à rien — il serait périmé
/// avant que l'utilisateur n'appuie dessus. L'appel part donc à l'appui, et
/// le lien est ouvert tout de suite après.
///
/// ## Pourquoi le PDF s'ouvre à l'extérieur
///
/// Afficher le PDF dans l'application demanderait un lecteur embarqué, donc
/// une dépendance de plus et deux moteurs de rendu à suivre (iOS, Android).
/// Le lecteur du téléphone sait déjà l'afficher, l'imprimer, l'envoyer par
/// WhatsApp et l'enregistrer — c'est-à-dire tout ce qu'on attend d'une
/// facture. [UrlExterne] reste la seule porte vers l'extérieur.
class BoutonFacture extends StatefulWidget {
  final String commandeId;

  /// Rendu compact pour la carte d'une liste ; plein pour la page détail.
  final bool compact;

  const BoutonFacture({
    super.key,
    required this.commandeId,
    this.compact = false,
  });

  @override
  State<BoutonFacture> createState() => _BoutonFactureState();
}

class _BoutonFactureState extends State<BoutonFacture> {
  bool _enVol = false;

  Future<void> _ouvrir() async {
    if (_enVol) return;
    setState(() => _enVol = true);
    try {
      final facture = await sl<CommandeRepository>().facture(widget.commandeId);
      if (!mounted) return;

      final url = facture.url;
      if (url == null) {
        // La pièce existe, son fichier n'est pas encore écrit. Le dire
        // exactement : « erreur » ferait croire à une commande sans facture.
        afficherInfo(
          context,
          'Le document est en cours de préparation. Réessayez dans un instant.',
        );
        return;
      }

      final ouverte = await UrlExterne.lancer(url);
      if (!mounted) return;
      if (!ouverte) {
        afficherErreur(
          context,
          'Aucune application ne peut ouvrir le PDF sur ce téléphone.',
        );
      }
    } on DioException catch (e) {
      if (!mounted) return;
      // 404 : commande payée avant la mise en service de la facturation, ou
      // paiement encaissé sur une commande annulée. Ce n'est pas une panne.
      final message = e.response?.statusCode == 404
          ? "Aucune facture n'a été émise pour cette commande."
          : 'Facture indisponible pour le moment. Réessayez dans un instant.';
      afficherErreur(context, message);
    } catch (_) {
      if (!mounted) return;
      afficherErreur(context, 'Facture indisponible pour le moment.');
    } finally {
      if (mounted) setState(() => _enVol = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final icone = _enVol
        ? const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColor.kPrimary,
            ),
          )
        : const Icon(Icons.picture_as_pdf_outlined, size: 20);

    if (widget.compact) {
      return TextButton.icon(
        onPressed: _enVol ? null : _ouvrir,
        icon: icone,
        label: const Text(
          'Facture',
          style: TextStyle(fontFamily: kPolice, fontWeight: FontWeight.w600),
        ),
        style: TextButton.styleFrom(
          foregroundColor: AppColor.kPrimary,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          minimumSize: const Size(0, 36),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      );
    }

    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: _enVol ? null : _ouvrir,
        icon: icone,
        label: const Text(
          'Voir la facture (PDF)',
          style: TextStyle(fontFamily: kPolice, fontWeight: FontWeight.w600),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColor.kPrimary,
          side: const BorderSide(color: AppColor.kPrimaryMedium),
          padding: const EdgeInsets.symmetric(vertical: 12),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/app_color.dart';
import '../../../../core/theme/police.dart';
import '../../../../core/widgets/messages.dart';
import '../../../../core/widgets/page_vendeur.dart';
import '../../../../core/widgets/ui_kit.dart';
import '../../../../injection_container.dart';
import '../../../catalogue/presentation/widgets/produit_card.dart'
    show formaterPrix;
import '../bloc/frais_livraison_bloc.dart';
import '../bloc/frais_livraison_event.dart';
import '../bloc/frais_livraison_state.dart';
import 'frais_livraison_form_page.dart';

/// Les frais de livraison du vendeur (GET/POST/PUT /frais-livraison).
///
/// Un vendeur n'a qu'un tarif, et l'écran le montre ainsi : « Ajouter » tant
/// qu'il n'y en a pas, puis le montant et « Modifier » — jamais les deux.
/// L'unicité est tenue par la base (clé unique sur `vendeurId`) ; ce que fait
/// l'écran, c'est ne pas proposer une action que le serveur refuserait.
class FraisLivraisonPage extends StatelessWidget {
  const FraisLivraisonPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => sl<FraisLivraisonBloc>()..add(ChargerFraisLivraison()),
      child: const _FraisLivraisonView(),
    );
  }
}

class _FraisLivraisonView extends StatelessWidget {
  const _FraisLivraisonView();

  /// Ouvre la saisie avec le bloc déjà en place : la page revient à jour
  /// d'elle-même, sans second appel au retour.
  Future<void> _ouvrirForm(BuildContext context, {int? montantActuel}) async {
    final bloc = context.read<FraisLivraisonBloc>();
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => BlocProvider.value(
          value: bloc,
          child: FraisLivraisonFormPage(montantActuel: montantActuel),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PageVendeur(
      titre: 'Frais de livraison',
      sousTitre: 'Ce que vous facturez pour livrer',
      corps: BlocConsumer<FraisLivraisonBloc, FraisLivraisonState>(
        listener: (context, state) {
          if (state is FraisLivraisonErreur) {
            afficherErreur(context, state.message);
          }
        },
        builder: (context, state) {
          if (state is FraisLivraisonChargement ||
              state is FraisLivraisonInitial) {
            return const Center(child: CircularProgressIndicator());
          }
          if (state is FraisLivraisonCharges) {
            // Tarif absent : rien d'autre que « Ajouter ». La phrase qui
            // explique ce qu'il advient d'une commande sans tarif est écrite
            // par le serveur, pas ici.
            if (!state.defini) {
              return Padding(
                padding: EdgeInsets.only(bottom: espaceBasVendeur(context)),
                child: EtatVide(
                  icone: Icons.local_shipping_outlined,
                  titre: 'Aucuns frais de livraison',
                  message: state.etat.message,
                  action: 'Ajouter',
                  onAction: () => _ouvrirForm(context),
                ),
              );
            }
            // Tarif enregistré : le montant, et « Modifier ». Le bouton
            // « Ajouter » a disparu — un second tarif n'existe pas.
            return ListView(
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                espaceBasVendeur(context),
              ),
              children: [
                _CarteTarif(montant: state.montant!),
                const SizedBox(height: 20),
                OutlinedButton.icon(
                  onPressed: () =>
                      _ouvrirForm(context, montantActuel: state.montant),
                  icon: const Icon(Icons.edit_outlined, size: 19),
                  label: const Text(
                    'Modifier',
                    style: TextStyle(
                      fontFamily: kPolice,
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColor.kPrimary,
                    minimumSize: const Size.fromHeight(50),
                    side: const BorderSide(color: AppColor.kLine),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ],
            );
          }
          // Erreur : la liste reste vide, le message est déjà passé en toast.
          return Padding(
            padding: EdgeInsets.only(bottom: espaceBasVendeur(context)),
            child: EtatVide(
              icone: Icons.wifi_off_rounded,
              titre: 'Frais de livraison indisponibles',
              action: 'Réessayer',
              onAction: () => context.read<FraisLivraisonBloc>().add(
                ChargerFraisLivraison(),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Le tarif enregistré : le montant en grand, et ce qu'il devient pour le
/// client. Une livraison offerte se dit, plutôt que de laisser lire « 0 FCFA »
/// sans savoir si c'est un oubli.
class _CarteTarif extends StatelessWidget {
  final int montant;
  const _CarteTarif({required this.montant});

  @override
  Widget build(BuildContext context) {
    final offerte = montant == 0;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColor.kWhite,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColor.kPrimary.withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: AppColor.kPrimaryLight,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.local_shipping_outlined,
              color: AppColor.kPrimary,
              size: 24,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Vos frais de livraison',
                  style: TextStyle(
                    fontFamily: kPolice,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppColor.kGrayscale40,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  offerte ? 'Livraison offerte' : formaterPrix(montant.toDouble()),
                  style: const TextStyle(
                    fontFamily: kPolice,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    height: 1.15,
                    color: AppColor.kGrayscaleDark100,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  offerte
                      ? 'Vos clients ne paient rien pour la livraison.'
                      : 'Ajoutés à chaque commande livrée.',
                  style: const TextStyle(
                    fontFamily: kPolice,
                    fontSize: 12,
                    color: AppColor.kGrayscale40,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/app_color.dart';
import '../../../../core/theme/police.dart';
import '../../../../core/widgets/libelle_obligatoire.dart';
import '../../../../core/widgets/messages.dart';
import '../../../../core/widgets/page_vendeur.dart';
import '../bloc/frais_livraison_bloc.dart';
import '../bloc/frais_livraison_event.dart';
import '../bloc/frais_livraison_state.dart';

/// Le plus haut tarif que le serveur accepte (`fraisLivraison.validation.js`).
/// Répété ici pour que la faute de frappe soit dite AVANT l'envoi, dans le
/// champ, plutôt qu'au retour d'un aller-retour réseau.
const int kFraisLivraisonMax = 100000;

/// Saisie du montant : création quand [montantActuel] est nul, modification
/// sinon. Le bloc est celui de la page appelante — l'écran qui l'a ouverte
/// se met donc à jour tout seul.
class FraisLivraisonFormPage extends StatefulWidget {
  final int? montantActuel;
  const FraisLivraisonFormPage({super.key, this.montantActuel});

  @override
  State<FraisLivraisonFormPage> createState() => _FraisLivraisonFormPageState();
}

class _FraisLivraisonFormPageState extends State<FraisLivraisonFormPage> {
  final _formKey = GlobalKey<FormState>();
  late final _montantCtrl = TextEditingController(
    text: widget.montantActuel?.toString() ?? '',
  );

  bool get _modification => widget.montantActuel != null;

  @override
  void dispose() {
    _montantCtrl.dispose();
    super.dispose();
  }

  /// Contrôles locaux seulement : ils ne dépendent d'aucun appel, et ils
  /// évitent un aller-retour pour une saisie vide. Tout le reste — le refus
  /// d'un second tarif, par exemple — est dit par le serveur.
  String? _valider(String? _) {
    final saisie = _montantCtrl.text.trim().replaceAll(RegExp(r'\s'), '');
    if (saisie.isEmpty) return 'Indiquez le montant de vos frais de livraison';
    final montant = int.tryParse(saisie);
    if (montant == null) return 'Indiquez un montant en chiffres';
    if (montant < 0) return 'Le montant ne peut pas être négatif';
    if (montant > kFraisLivraisonMax) {
      return 'Le montant ne peut pas dépasser $kFraisLivraisonMax FCFA';
    }
    return null;
  }

  void _enregistrer() {
    if (!_formKey.currentState!.validate()) return;
    final montant = int.parse(
      _montantCtrl.text.trim().replaceAll(RegExp(r'\s'), ''),
    );
    final bloc = context.read<FraisLivraisonBloc>();
    bloc.add(
      _modification
          ? ModifierFraisLivraison(montant)
          : CreerFraisLivraison(montant),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ScaffoldMarine(
      backgroundColor: AppColor.kBackground,
      appBar: AppBar(
        title: Text(
          _modification
              ? 'Modifier les frais de livraison'
              : 'Ajouter des frais de livraison',
        ),
      ),
      body: BlocConsumer<FraisLivraisonBloc, FraisLivraisonState>(
        listener: (context, state) {
          if (state is FraisLivraisonErreur) {
            afficherErreur(context, state.message);
          } else if (state is FraisLivraisonCharges && state.succes != null) {
            // La phrase vient du serveur : l'application la relaie telle
            // quelle au lieu d'en écrire une à elle.
            afficherSucces(context, state.succes!);
            Navigator.of(context).pop(true);
          }
        },
        builder: (context, state) {
          final enCours = state is FraisLivraisonChargement;
          return Form(
            key: _formKey,
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                24 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                TextFormField(
                  controller: _montantCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  autofocus: !_modification,
                  validator: _valider,
                  decoration: const InputDecoration(
                    label: LibelleObligatoire('Montant'),
                    suffixText: 'FCFA',
                    helperText:
                        'Ce montant est ajouté à chaque commande livrée. '
                        'Mettez 0 si vous offrez la livraison.',
                    helperMaxLines: 3,
                  ),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: enCours ? null : _enregistrer,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColor.kPrimary,
                    foregroundColor: AppColor.kWhite,
                    elevation: 0,
                    minimumSize: const Size.fromHeight(52),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: enCours
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColor.kWhite,
                          ),
                        )
                      : Text(
                          _modification ? 'Enregistrer' : 'Ajouter',
                          style: const TextStyle(
                            fontFamily: kPolice,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

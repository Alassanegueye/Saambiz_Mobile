import 'package:flutter/material.dart';

import '../../../../core/theme/app_color.dart';
import '../../../../core/theme/police.dart';
import '../../../../core/utils/dates.dart';
import '../../../../core/widgets/ui_kit.dart';
import '../filtres_conversations.dart';

/// La feuille de filtres des conversations : période, interlocuteur, état.
///
/// Même forme que celle des notifications, et pour la même raison : les deux
/// écrans se filtrent côte à côte. Elle travaille sur une copie des réglages
/// et ne rend quelque chose que lorsqu'on valide — refermer d'un geste laisse
/// donc la liste intacte.
class FeuilleFiltresConversations extends StatefulWidget {
  final FiltresConversations filtres;

  /// Un acheteur n'a pas de clients : la puce « Clients » ne lui dirait rien.
  final bool pourVendeur;

  const FeuilleFiltresConversations({
    super.key,
    required this.filtres,
    this.pourVendeur = false,
  });

  @override
  State<FeuilleFiltresConversations> createState() =>
      _FeuilleFiltresConversationsState();
}

class _FeuilleFiltresConversationsState
    extends State<FeuilleFiltresConversations> {
  late FiltresConversations _reglages = widget.filtres;

  /// Le calendrier ne remonte pas plus loin que l'application elle-même, et
  /// ne va pas au-delà d'aujourd'hui : un message daté de demain n'existe pas.
  static final _premierJour = DateTime(2024, 1, 1);

  /// Les trois puces, ou deux seulement côté acheteur.
  List<AvecQui> get _interlocuteurs =>
      widget.pourVendeur ? AvecQui.values : [AvecQui.tous, AvecQui.boutiques];

  Future<void> _choisirDate({required bool debut}) async {
    final maintenant = DateTime.now();
    final aujourdhui = DateTime(
      maintenant.year,
      maintenant.month,
      maintenant.day,
    );
    final choisie = await showDatePicker(
      context: context,
      initialDate: (debut ? _reglages.du : _reglages.au) ?? aujourdhui,
      firstDate: _premierJour,
      lastDate: aujourdhui,
      helpText: debut ? 'Depuis le' : 'Jusqu’au',
      cancelText: 'Annuler',
      confirmText: 'Choisir',
      builder: (context, enfant) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(
            context,
          ).colorScheme.copyWith(primary: AppColor.kPrimary),
        ),
        child: enfant!,
      ),
    );
    if (choisie == null || !mounted) return;
    setState(() {
      // On ne nomme que la borne touchée : `copyWith` laisse l'autre où elle
      // est, y compris quand elle est nulle.
      var maj = debut
          ? _reglages.copyWith(
              periode: PeriodeConversations.personnalisee,
              du: choisie,
            )
          : _reglages.copyWith(
              periode: PeriodeConversations.personnalisee,
              au: choisie,
            );
      // Deux bornes à l'envers ne rendraient rien : on recale l'autre sur
      // celle qu'on vient de poser, plutôt que de refuser le choix.
      final d = maj.du, a = maj.au;
      if (d != null && a != null && d.isAfter(a)) {
        maj = debut ? maj.copyWith(au: choisie) : maj.copyWith(du: choisie);
      }
      _reglages = maj;
    });
  }

  @override
  Widget build(BuildContext context) {
    final peutValider = !_reglages.periodeIncomplete;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColor.kWhite,
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColor.kGrayscale20,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Filtrer',
                      style: TextStyle(
                        fontFamily: kPolice,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppColor.kGrayscaleDark100,
                      ),
                    ),
                  ),
                  if (_reglages.nombreDeReglages > 0)
                    TextButton(
                      onPressed: () =>
                          setState(() => _reglages = _reglages.sansReglages),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 36),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        'Réinitialiser',
                        style: TextStyle(
                          fontFamily: kPolice,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: AppColor.kGrayscale40,
                        ),
                      ),
                    ),
                ],
              ),

              // Nommée en entier : la période porte sur le dernier message
              // échangé, pas sur l'ouverture de la conversation.
              _titre('Période du dernier message'),
              _puces([
                for (final p in PeriodeConversations.values)
                  PuceFiltre(
                    libelle: p.libelle,
                    active: _reglages.periode == p,
                    onTap: () => setState(() {
                      // Quitter « Personnalisée » efface les deux dates :
                      // laissées là, elles reviendraient sans prévenir au
                      // prochain passage sur cette puce.
                      _reglages = p == PeriodeConversations.personnalisee
                          ? _reglages.copyWith(periode: p)
                          : _reglages.copyWith(periode: p, du: null, au: null);
                    }),
                  ),
              ]),

              if (_reglages.periode == PeriodeConversations.personnalisee) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _champDate(
                        'Du',
                        _reglages.du,
                        () => _choisirDate(debut: true),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _champDate(
                        'Au',
                        _reglages.au,
                        () => _choisirDate(debut: false),
                      ),
                    ),
                  ],
                ),
                if (!peutValider)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text(
                      'Choisissez au moins une date.',
                      style: TextStyle(
                        fontFamily: kPolice,
                        fontSize: 12,
                        color: AppColor.kErreur,
                      ),
                    ),
                  ),
              ],

              _titre('Interlocuteur'),
              _puces([
                for (final a in _interlocuteurs)
                  PuceFiltre(
                    libelle: a.libelle,
                    active: _reglages.avec == a,
                    onTap: () =>
                        setState(() => _reglages = _reglages.copyWith(avec: a)),
                  ),
              ]),

              _titre('État'),
              _puces([
                PuceFiltre(
                  libelle: 'Toutes',
                  active: !_reglages.nonLues,
                  onTap: () => setState(
                    () => _reglages = _reglages.copyWith(nonLues: false),
                  ),
                ),
                PuceFiltre(
                  libelle: 'Non lues seulement',
                  active: _reglages.nonLues,
                  onTap: () => setState(
                    () => _reglages = _reglages.copyWith(nonLues: true),
                  ),
                ),
              ]),

              const SizedBox(height: 22),
              SizedBox(
                height: 50,
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: peutValider
                      ? () => Navigator.of(context).pop(_reglages)
                      : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColor.kPrimary,
                    foregroundColor: AppColor.kWhite,
                    disabledBackgroundColor: AppColor.kGrayscale20,
                    disabledForegroundColor: AppColor.kGrayscale30,
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: const Text(
                    'Voir les conversations',
                    style: TextStyle(
                      fontFamily: kPolice,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _titre(String texte) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 10),
    child: Text(
      texte,
      style: const TextStyle(
        fontFamily: kPolice,
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        color: AppColor.kGrayscale40,
      ),
    ),
  );

  Widget _puces(List<Widget> enfants) =>
      Wrap(spacing: 8, runSpacing: 8, children: enfants);

  Widget _champDate(String etiquette, DateTime? valeur, VoidCallback onTap) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          etiquette,
          style: const TextStyle(
            fontFamily: kPolice,
            fontSize: 11.5,
            color: AppColor.kGrayscale40,
          ),
        ),
        const SizedBox(height: 5),
        Material(
          color: AppColor.kSurface,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: valeur == null
                      ? AppColor.kGrayscale20
                      : AppColor.kPrimaryBorder,
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.calendar_today_rounded,
                    size: 15,
                    color: AppColor.kPrimary,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      valeur == null ? 'Choisir' : dateCourte.format(valeur),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: kPolice,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: valeur == null
                            ? AppColor.kGrayscale30
                            : AppColor.kGrayscaleDark100,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

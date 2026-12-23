import 'package:saambiz/core/widgets/champ_a_completer.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/errors/message_erreur.dart';
import '../../../../core/theme/app_color.dart';
import '../../../../core/theme/police.dart';
import '../../../../core/widgets/messages.dart';
import '../../../../core/widgets/page_vendeur.dart';
import '../../../../core/widgets/ui_kit.dart';
import '../../../../injection_container.dart';
import '../../../catalogue/presentation/widgets/produit_card.dart'
    show formaterPrix;
import '../../data/models/portefeuille_models.dart';
import '../../data/portefeuille_service.dart';

/// Le portefeuille du vendeur : ce que la plateforme lui doit.
///
/// ## Ce que cet écran doit dire, et dans cet ordre
///
///  1. **combien est versable aujourd'hui** — le seul chiffre sur lequel il
///     peut agir ;
///  2. **combien arrive** — encaissé, pas encore livré, donc encore
///     annulable. Séparé du premier, jamais additionné avec lui : les
///     confondre ferait réclamer une somme que le serveur refuserait, et le
///     refus passerait pour une panne ;
///  3. **d'où ça vient** — l'historique. C'est lui qui transforme un chiffre
///     en quelque chose de vérifiable. Un solde sans historique demande au
///     vendeur de croire la plateforme sur parole, à propos de son argent.
///
/// Le bouton de demande n'est actif que lorsque le serveur dit qu'il peut
/// l'être (`versementPossible`), et l'écran explique pourquoi quand il ne
/// l'est pas : un bouton grisé sans raison est une impasse.
class PortefeuillePage extends StatefulWidget {
  const PortefeuillePage({super.key});

  @override
  State<PortefeuillePage> createState() => _PortefeuillePageState();
}

class _PortefeuillePageState extends State<PortefeuillePage> {
  late final PortefeuilleService _service = PortefeuilleService(sl<Dio>());

  ResumePortefeuille? _resume;
  List<MouvementPortefeuille> _mouvements = const [];
  List<Versement> _versements = const [];
  bool _chargement = true;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  Future<void> _charger() async {
    if (mounted) setState(() => _erreur = null);
    try {
      // Les trois lectures en parallèle : elles ne dépendent pas l'une de
      // l'autre, et l'écran n'est complet qu'avec les trois.
      final resultats = await Future.wait([
        _service.resume(),
        _service.mouvements(),
        _service.versements(),
      ]);
      if (!mounted) return;
      setState(() {
        _resume = resultats[0] as ResumePortefeuille;
        _mouvements = resultats[1] as List<MouvementPortefeuille>;
        _versements = resultats[2] as List<Versement>;
        _chargement = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erreur = messageErreurReseau(e);
        _chargement = false;
      });
    }
  }

  Future<void> _ouvrirDemande() async {
    final resume = _resume;
    if (resume == null) return;
    final demande = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _FeuilleDemande(service: _service, resume: resume),
    );
    if (demande == true && mounted) await _charger();
  }

  @override
  Widget build(BuildContext context) {
    return PageVendeur(
      titre: 'Mon portefeuille',
      sousTitre: 'Ce que SaamBiz vous doit',
      corps: RefreshIndicator(onRefresh: _charger, child: _corps()),
    );
  }

  Widget _corps() {
    if (_chargement) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_erreur != null) {
      return EtatVide(
        icone: Icons.wifi_off_rounded,
        titre: 'Portefeuille indisponible',
        message: _erreur,
        action: 'Réessayer',
        onAction: _charger,
      );
    }

    final resume = _resume!;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: EdgeInsets.fromLTRB(16, 16, 16, espaceBasVendeur(context)),
      children: [
        _CarteDisponible(resume: resume, onDemander: _ouvrirDemande),
        if (resume.enAttente > 0) ...[
          const SizedBox(height: 12),
          _LigneInfo(
            icone: Icons.schedule_rounded,
            titre: 'En cours de vente',
            montant: resume.enAttente,
            explication:
                'Encaissé, en attente de livraison. Versable une fois la '
                'commande livrée.',
          ),
        ],
        if (resume.totalVerse > 0) ...[
          const SizedBox(height: 12),
          _LigneInfo(
            icone: Icons.check_circle_outline_rounded,
            titre: 'Déjà versé',
            montant: resume.totalVerse,
            explication: 'Total des virements reçus depuis le début.',
          ),
        ],
        const SizedBox(height: 26),
        const EnteteSection('Mes virements'),
        const SizedBox(height: 10),
        if (_versements.isEmpty)
          const _Vide(texte: 'Aucune demande de virement pour l’instant.')
        else
          ..._versements.map((v) => _CarteVersement(versement: v)),
        const SizedBox(height: 26),
        const EnteteSection('Historique'),
        const SizedBox(height: 10),
        if (_mouvements.isEmpty)
          const _Vide(
            texte:
                'Vos encaissements apparaîtront ici dès votre première '
                'commande livrée et payée en ligne.',
          )
        else
          ..._mouvements.map((m) => _LigneMouvement(mouvement: m)),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  Le chiffre du haut
// ─────────────────────────────────────────────────────────────────────────────

class _CarteDisponible extends StatelessWidget {
  final ResumePortefeuille resume;
  final VoidCallback onDemander;

  const _CarteDisponible({required this.resume, required this.onDemander});

  /// La phrase qui remplace le bouton quand il ne peut pas être pressé.
  ///
  /// Toujours une raison, jamais un bouton grisé muet : le vendeur doit savoir
  /// s'il doit attendre une livraison, attendre un virement, ou vendre encore.
  String? get _empechement {
    if (resume.versementEnCours != null) {
      return 'Une demande de ${formaterPrix(resume.versementEnCours!.montant)} '
          'est en cours de traitement.';
    }
    if (resume.disponible < resume.montantMinimum) {
      return 'Le montant minimum pour un virement est de '
          '${formaterPrix(resume.montantMinimum)}.';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final empechement = _empechement;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColor.kPrimary,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Disponible maintenant',
            style: TextStyle(
              fontFamily: kPolice,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: Colors.white70,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            formaterPrix(resume.disponible),
            style: const TextStyle(
              fontFamily: kPolice,
              fontSize: 30,
              fontWeight: FontWeight.w800,
              height: 1.1,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: resume.versementPossible ? onDemander : null,
              style: FilledButton.styleFrom(
                backgroundColor: AppColor.kSecondary,
                foregroundColor: AppColor.kPrimary,
                disabledBackgroundColor: Colors.white24,
                disabledForegroundColor: Colors.white60,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.south_west_rounded, size: 18),
              label: const Text(
                'Demander un virement',
                style: TextStyle(
                  fontFamily: kPolice,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          if (empechement != null) ...[
            const SizedBox(height: 10),
            Text(
              empechement,
              style: const TextStyle(
                fontFamily: kPolice,
                fontSize: 12,
                height: 1.4,
                color: Colors.white70,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LigneInfo extends StatelessWidget {
  final IconData icone;
  final String titre;
  final double montant;
  final String explication;

  const _LigneInfo({
    required this.icone,
    required this.titre,
    required this.montant,
    required this.explication,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColor.kWhite,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icone, size: 20, color: AppColor.kGrayscale40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      titre,
                      style: const TextStyle(
                        fontFamily: kPolice,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: AppColor.kGrayscaleDark100,
                      ),
                    ),
                    Text(
                      formaterPrix(montant),
                      style: const TextStyle(
                        fontFamily: kPolice,
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColor.kGrayscaleDark100,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  explication,
                  style: const TextStyle(
                    fontFamily: kPolice,
                    fontSize: 11.5,
                    height: 1.35,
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

// ─────────────────────────────────────────────────────────────────────────────
//  Les listes
// ─────────────────────────────────────────────────────────────────────────────

class _Vide extends StatelessWidget {
  final String texte;
  const _Vide({required this.texte});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Text(
      texte,
      style: const TextStyle(
        fontFamily: kPolice,
        fontSize: 12.5,
        height: 1.4,
        color: AppColor.kGrayscale40,
      ),
    ),
  );
}

class _LigneMouvement extends StatelessWidget {
  final MouvementPortefeuille mouvement;
  const _LigneMouvement({required this.mouvement});

  @override
  Widget build(BuildContext context) {
    final credit = mouvement.estCredit;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: credit ? AppColor.kSecondaryLight : AppColor.kBackground2,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              credit ? Icons.south_west_rounded : Icons.north_east_rounded,
              size: 17,
              color: credit ? AppColor.kSecondaryDark : AppColor.kGrayscale40,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  mouvement.libelle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: kPolice,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    height: 1.3,
                    color: AppColor.kGrayscaleDark100,
                  ),
                ),
                if (mouvement.date != null)
                  Text(
                    _jour(mouvement.date!),
                    style: const TextStyle(
                      fontFamily: kPolice,
                      fontSize: 11.5,
                      color: AppColor.kGrayscale40,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            // Le signe est explicite des deux côtés : « 27 000 » seul, dans
            // une liste qui mêle entrées et sorties, ne dit pas dans quel sens
            // l'argent est allé.
            '${credit ? '+' : '−'} ${formaterPrix(mouvement.montant.abs())}',
            style: TextStyle(
              fontFamily: kPolice,
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: credit
                  ? AppColor.kSecondaryDark
                  : AppColor.kGrayscaleDark100,
            ),
          ),
        ],
      ),
    );
  }
}

class _CarteVersement extends StatelessWidget {
  final Versement versement;
  const _CarteVersement({required this.versement});

  (String, Color) get _etat {
    if (versement.payee) return ('Virement effectué', const Color(0xFF12805C));
    if (versement.rejetee) return ('Refusé', const Color(0xFFD93A2B));
    return ('En cours de traitement', AppColor.kSecondaryDark);
  }

  @override
  Widget build(BuildContext context) {
    final (libelle, couleur) = _etat;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColor.kWhite,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                formaterPrix(versement.montant),
                style: const TextStyle(
                  fontFamily: kPolice,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: AppColor.kGrayscaleDark100,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: couleur.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  libelle,
                  style: TextStyle(
                    fontFamily: kPolice,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: couleur,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${versement.libelleMethode} · ${versement.numero}'
            '${versement.demandeeLe != null ? ' · ${_jour(versement.demandeeLe!)}' : ''}',
            style: const TextStyle(
              fontFamily: kPolice,
              fontSize: 11.5,
              color: AppColor.kGrayscale40,
            ),
          ),
          // Le motif d'un refus s'affiche TOUJOURS : c'est la seule chose qui
          // dit au vendeur quoi corriger avant de redemander.
          if (versement.motifRejet != null) ...[
            const SizedBox(height: 8),
            Text(
              versement.motifRejet!,
              style: const TextStyle(
                fontFamily: kPolice,
                fontSize: 12,
                height: 1.4,
                color: Color(0xFFD93A2B),
              ),
            ),
          ],
          if (versement.reference != null) ...[
            const SizedBox(height: 6),
            Text(
              'Référence : ${versement.reference}',
              style: const TextStyle(
                fontFamily: kPolice,
                fontSize: 11.5,
                color: AppColor.kGrayscale40,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// « 20/12/2026 » — court, lisible, sans dépendance de localisation.
String _jour(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

// ─────────────────────────────────────────────────────────────────────────────
//  La demande
// ─────────────────────────────────────────────────────────────────────────────

/// Le formulaire de demande, en feuille basse.
///
/// Le montant est pré-rempli avec la totalité du disponible : c'est ce que le
/// vendeur demande neuf fois sur dix, et le laisser vide l'obligerait à
/// recopier un chiffre qu'il vient de lire au-dessus.
class _FeuilleDemande extends StatefulWidget {
  final PortefeuilleService service;
  final ResumePortefeuille resume;

  const _FeuilleDemande({required this.service, required this.resume});

  @override
  State<_FeuilleDemande> createState() => _FeuilleDemandeState();
}

class _FeuilleDemandeState extends State<_FeuilleDemande> {
  final _cleForm = GlobalKey<FormState>();
  late final TextEditingController _montant = TextEditingController(
    text: widget.resume.disponible.round().toString(),
  );
  final _numero = TextEditingController();
  String _methode = 'wave';
  bool _envoi = false;

  @override
  void dispose() {
    _montant.dispose();
    _numero.dispose();
    super.dispose();
  }

  String? _validerMontant(String? saisie) {
    final valeur = double.tryParse((saisie ?? '').trim().replaceAll(' ', ''));
    if (valeur == null || valeur <= 0) return 'Indiquez un montant.';
    if (valeur < widget.resume.montantMinimum) {
      return 'Minimum ${formaterPrix(widget.resume.montantMinimum)}.';
    }
    // Le serveur revérifie, sous verrou : ce contrôle-ci évite seulement un
    // aller-retour pour une erreur visible à l'écran.
    if (valeur > widget.resume.disponible) {
      return 'Vous avez ${formaterPrix(widget.resume.disponible)} disponibles.';
    }
    return null;
  }

  Future<void> _envoyer() async {
    if (!(_cleForm.currentState?.validate() ?? false)) {
      // La feuille tient dans un écran : les messages rouges sont sous les
      // yeux du vendeur, le bandeau dit seulement lesquels.
      final manques = <String>[
        if (_validerMontant(_montant.text) != null) 'Montant',
        if (_numero.text.trim().length < 9) 'Numéro à créditer',
      ];
      afficherChampManquant(context, Champ.plusieurs(manques));
      return;
    }
    setState(() => _envoi = true);
    try {
      await widget.service.demander(
        montant: double.parse(_montant.text.trim().replaceAll(' ', '')),
        methode: _methode,
        numero: _numero.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
      afficherSucces(
        context,
        'Votre demande est enregistrée. Vous serez prévenu dès le virement effectué.',
        titre: 'Demande envoyée',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _envoi = false);
      // Le message du serveur, tel quel : « solde insuffisant », « demande
      // déjà en cours ». Le réécrire ici le figerait dans cette version.
      afficherErreur(context, messageErreurReseau(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        decoration: const BoxDecoration(
          color: AppColor.kBackground,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Form(
          key: _cleForm,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColor.kGrayscale40,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Demander un virement',
                style: TextStyle(
                  fontFamily: kPolice,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColor.kGrayscaleDark100,
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _montant,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: _deco('Montant', 'En FCFA'),
                validator: _validerMontant,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _ChoixMethode(
                      libelle: 'Wave',
                      valeur: 'wave',
                      choisi: _methode,
                      onChoisir: (v) => setState(() => _methode = v),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _ChoixMethode(
                      libelle: 'Orange Money',
                      valeur: 'orange_money',
                      choisi: _methode,
                      onChoisir: (v) => setState(() => _methode = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _numero,
                keyboardType: TextInputType.phone,
                decoration: _deco('Numéro à créditer', 'Ex. : 77 123 45 67'),
                validator: (v) => (v ?? '').trim().length < 9
                    ? 'Indiquez le numéro qui recevra l’argent.'
                    : null,
              ),
              const SizedBox(height: 8),
              const Text(
                // Dit pourquoi le numéro est redemandé à chaque fois plutôt
                // que mémorisé : c'est l'occasion de le relire.
                'Vérifiez ce numéro : c’est lui qui recevra l’argent.',
                style: TextStyle(
                  fontFamily: kPolice,
                  fontSize: 11.5,
                  height: 1.4,
                  color: AppColor.kGrayscale40,
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _envoi ? null : _envoyer,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColor.kPrimary,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: _envoi
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'Envoyer la demande',
                          style: TextStyle(
                            fontFamily: kPolice,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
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

  InputDecoration _deco(String libelle, String indice) => InputDecoration(
    labelText: libelle,
    hintText: indice,
    filled: true,
    fillColor: AppColor.kWhite,
    labelStyle: const TextStyle(fontFamily: kPolice, fontSize: 13.5),
    hintStyle: const TextStyle(
      fontFamily: kPolice,
      fontSize: 13,
      color: AppColor.kGrayscale40,
    ),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide.none,
    ),
  );
}

class _ChoixMethode extends StatelessWidget {
  final String libelle;
  final String valeur;
  final String choisi;
  final ValueChanged<String> onChoisir;

  const _ChoixMethode({
    required this.libelle,
    required this.valeur,
    required this.choisi,
    required this.onChoisir,
  });

  @override
  Widget build(BuildContext context) {
    final actif = choisi == valeur;
    return GestureDetector(
      onTap: () => onChoisir(valeur),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 13),
        decoration: BoxDecoration(
          color: actif ? AppColor.kPrimary : AppColor.kWhite,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Center(
          child: Text(
            libelle,
            style: TextStyle(
              fontFamily: kPolice,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: actif ? Colors.white : AppColor.kGrayscaleDark100,
            ),
          ),
        ),
      ),
    );
  }
}

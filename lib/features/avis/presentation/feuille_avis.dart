import 'package:saambiz/core/widgets/messages.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../../core/errors/message_erreur.dart';
import '../../../core/services/token_service.dart';
import '../../../core/theme/app_color.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/texte.dart';
import '../../../core/widgets/image_reseau.dart';
import '../../../injection_container.dart';
import '../data/avis_remote_datasource.dart';

/// Avis d'une boutique : les lire, laisser le sien, le corriger, le retirer.
///
/// La fiche boutique n'affiche que la note moyenne : cette feuille dit d'où
/// elle vient, et permet de la contredire.
///
/// Ouvert aux visiteurs sans compte en lecture : la liste s'affiche, et
/// l'invitation à se connecter remplace le formulaire.
Future<void> ouvrirAvisBoutique(
  BuildContext context, {
  required String boutiqueId,
  required String nomBoutique,
}) {
  return _ouvrir(
    context,
    _CibleAvis.boutique(id: boutiqueId, nom: nomBoutique),
  );
}

/// Avis d'un PRODUIT : « est-ce que ça taille petit ? »
///
/// C'est l'avis produit qui décide de l'achat, et c'est lui qu'un client
/// cherche avant de payer. Il est compté à part de celui de la boutique :
/// noter le vendeur et noter l'article sont deux jugements différents.
///
/// [boutiqueId] est facultatif — le serveur retrouve la boutique par le
/// vendeur de l'article quand l'application ne la connaît pas.
Future<void> ouvrirAvisProduit(
  BuildContext context, {
  required String produitId,
  required String nomProduit,
  String? boutiqueId,
}) {
  return _ouvrir(
    context,
    _CibleAvis.produit(id: produitId, nom: nomProduit, boutiqueId: boutiqueId),
  );
}

Future<void> _ouvrir(BuildContext context, _CibleAvis cible) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _FeuilleAvis(cible: cible),
  );
}

/// Ce que la feuille note : une boutique, ou un article de cette boutique.
///
/// Un seul écran pour les deux, parce que c'est la même chose qu'on lit et
/// qu'on écrit. Deux écrans auraient voulu dire deux fois le badge « achat
/// vérifié », deux fois le formulaire, deux fois la suppression — et un jour,
/// deux comportements différents.
class _CibleAvis {
  final String id;
  final String nom;
  final bool estProduit;

  /// La boutique de l'article, quand on la connaît.
  final String? boutiqueId;

  const _CibleAvis._({
    required this.id,
    required this.nom,
    required this.estProduit,
    this.boutiqueId,
  });

  factory _CibleAvis.boutique({required String id, required String nom}) =>
      _CibleAvis._(id: id, nom: nom, estProduit: false);

  factory _CibleAvis.produit({
    required String id,
    required String nom,
    String? boutiqueId,
  }) =>
      _CibleAvis._(id: id, nom: nom, estProduit: true, boutiqueId: boutiqueId);

  String get invite => estProduit
      ? 'Connectez-vous pour donner votre avis sur cet article.'
      : 'Connectez-vous pour laisser votre avis sur cette boutique.';
}

class _FeuilleAvis extends StatefulWidget {
  final _CibleAvis cible;

  const _FeuilleAvis({required this.cible});

  @override
  State<_FeuilleAvis> createState() => _FeuilleAvisState();
}

class _FeuilleAvisState extends State<_FeuilleAvis> {
  late final AvisRemoteDataSource _source = AvisRemoteDataSource(sl<Dio>());
  final _commentaire = TextEditingController();

  _CibleAvis get _cible => widget.cible;

  ListeAvis _liste = ListeAvis.vide;
  Avis? _mien;
  int _note = 0;

  bool _chargement = true;
  bool _envoi = false;
  bool _connecte = false;
  String? _erreur;

  @override
  void initState() {
    super.initState();
    _charger();
  }

  @override
  void dispose() {
    _commentaire.dispose();
    super.dispose();
  }

  Future<void> _charger() async {
    setState(() {
      _chargement = true;
      _erreur = null;
    });
    try {
      final connecte = await sl<TokenService>().isAuthenticated;
      final liste = _cible.estProduit
          ? await _source.avisProduit(_cible.id)
          : await _source.avisBoutique(_cible.id);

      // L'avis personnel n'est demandé que si quelqu'un est connecté : la
      // route exige une session, et l'appeler en invité produirait un 401
      // qui n'apprendrait rien à personne.
      Avis? mien;
      if (connecte) {
        try {
          mien = _cible.estProduit
              ? await _source.monAvisProduit(_cible.id)
              : await _source.monAvis(_cible.id);
        } on DioException {
          // Pas d'avis, ou session expirée : la lecture publique suffit.
          mien = null;
        }
      }

      if (!mounted) return;
      setState(() {
        _connecte = connecte;
        _liste = liste;
        _mien = mien;
        _note = mien?.note ?? 0;
        _commentaire.text = mien?.commentaire ?? '';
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

  Future<void> _envoyer() async {
    if (_note < 1) {
      setState(() => _erreur = 'Choisissez une note entre 1 et 5 étoiles.');
      return;
    }
    setState(() {
      _envoi = true;
      _erreur = null;
    });
    try {
      await _source.laisser(
        boutiqueId: _cible.estProduit ? _cible.boutiqueId : _cible.id,
        produitId: _cible.estProduit ? _cible.id : null,
        note: _note,
        commentaire: _commentaire.text,
      );
      if (!mounted) return;
      afficherSucces(
        context,
        _mien == null
            ? 'Merci, votre avis est publié.'
            : 'Avis mis à jour avec succès',
      );
      await _charger();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erreur = messageErreurReseau(e);
        _envoi = false;
      });
      return;
    }
    if (mounted) setState(() => _envoi = false);
  }

  Future<void> _supprimer() async {
    final confirme = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Retirer votre avis ?'),
        content: const Text(
          'Votre note et votre commentaire seront effacés. '
          'Vous pourrez en laisser un autre plus tard.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Retirer'),
          ),
        ],
      ),
    );
    if (confirme != true) return;

    setState(() => _envoi = true);
    try {
      if (_cible.estProduit) {
        await _source.supprimerProduit(_cible.id);
      } else {
        await _source.supprimer(_cible.id);
      }
      if (!mounted) return;
      afficherSucces(context, 'Votre avis a été retiré.');
      setState(() {
        _mien = null;
        _note = 0;
        _commentaire.clear();
      });
      await _charger();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erreur = messageErreurReseau(e);
        _envoi = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // La feuille monte avec le clavier : sans cela, le champ de commentaire
    // se retrouve caché dès qu'on le touche.
    final clavier = MediaQuery.viewInsetsOf(context).bottom;

    return Stack(
      fit: StackFit.passthrough,
      children: [
        // Le blanc de la feuille continue sous le clavier : c'est lui qui se
        // voit derrière ses coins arrondis, et non la page assombrie.
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: clavier,
          child: const ColoredBox(color: Colors.white),
        ),
        Padding(
          padding: EdgeInsets.only(bottom: clavier),
          child: DraggableScrollableSheet(
            initialChildSize: 0.75,
            minChildSize: 0.5,
            maxChildSize: 0.95,
            expand: false,
            builder: (context, controleur) => DecoratedBox(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              ),
              child: _chargement
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 64),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : ListView(
                      controller: controleur,
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                      children: [
                        const _Poignee(),
                        const SizedBox(height: 12),
                        _enTete(),
                        const SizedBox(height: 20),
                        if (_connecte) _formulaire() else _inviteConnexion(),
                        if (_erreur != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            _erreur!,
                            style: const TextStyle(color: Color(0xFFC6382B)),
                          ),
                        ],
                        const SizedBox(height: 24),
                        _listeAvis(),
                      ],
                    ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _enTete() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        _cible.nom,
        style: const TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.w800,
          color: AppColor.kPrimary,
        ),
      ),
      const SizedBox(height: 6),
      Row(
        children: [
          const Icon(Icons.star_rounded, color: AppColor.kSecondary, size: 22),
          const SizedBox(width: 4),
          Text(
            _liste.total == 0 ? '—' : noteLisible(_liste.moyenne),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(width: 8),
          Text(
            _liste.total == 0
                ? 'Aucun avis pour le moment'
                : '${_liste.total} avis',
            style: const TextStyle(color: Colors.black54),
          ),
        ],
      ),
      // La répartition par note, barre par barre. Un 4,2 fait de
      // quatre-vingts « 4 » ne se lit pas comme un 4,2 fait de moitié de
      // « 5 » et de moitié de « 3 », et c'est cela qu'un acheteur cherche.
      if (_liste.total > 0 && _liste.repartition.isNotEmpty) ...[
        const SizedBox(height: 14),
        _Repartition(repartition: _liste.repartition, total: _liste.total),
      ],
    ],
  );

  Widget _inviteConnexion() => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: const Color(0xFFF4F5F8),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Text(_cible.invite, style: const TextStyle(color: Colors.black87)),
  );

  Widget _formulaire() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        _mien == null ? 'Votre avis' : 'Votre avis (modifiable)',
        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 10),
      Row(
        children: List.generate(5, (i) {
          final valeur = i + 1;
          return IconButton(
            onPressed: _envoi ? null : () => setState(() => _note = valeur),
            icon: Icon(
              valeur <= _note ? Icons.star_rounded : Icons.star_border_rounded,
              color: AppColor.kSecondary,
              size: 32,
            ),
            tooltip: '$valeur étoile${valeur > 1 ? 's' : ''}',
          );
        }),
      ),
      const SizedBox(height: 8),
      TextField(
        controller: _commentaire,
        enabled: !_envoi,
        maxLines: 3,
        maxLength: 500,
        decoration: const InputDecoration(
          hintText: 'Votre commentaire (facultatif)',
          border: OutlineInputBorder(),
        ),
      ),
      const SizedBox(height: 4),
      Row(
        children: [
          Expanded(
            child: FilledButton(
              onPressed: _envoi ? null : _envoyer,
              child: Text(_mien == null ? 'Publier mon avis' : 'Enregistrer'),
            ),
          ),
          if (_mien != null) ...[
            const SizedBox(width: 12),
            TextButton(
              onPressed: _envoi ? null : _supprimer,
              child: const Text('Retirer'),
            ),
          ],
        ],
      ),
    ],
  );

  Widget _listeAvis() {
    if (_liste.avis.isEmpty) {
      return const Text(
        'Soyez le premier à donner votre avis.',
        style: TextStyle(color: Colors.black54),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Ce qu’en disent les clients',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 12),
        for (final avis in _liste.avis) _ligneAvis(avis),
      ],
    );
  }

  Widget _ligneAvis(Avis avis) => Padding(
    padding: const EdgeInsets.only(bottom: 18),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipOval(
          child: ImageReseau(
            avis.photoAuteur,
            width: 38,
            height: 38,
            largeurServeur: 114,
            repli: const ColoredBox(
              color: Color(0xFFEDF0F8),
              child: Icon(Icons.person_outline, size: 20),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      avis.auteur,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (avis.date != null)
                    Text(
                      dateCourte.format(avis.date!),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Colors.black45,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  ...List.generate(
                    5,
                    (i) => Icon(
                      i < avis.note
                          ? Icons.star_rounded
                          : Icons.star_border_rounded,
                      size: 15,
                      color: AppColor.kSecondary,
                    ),
                  ),
                  // Le badge informe sans faire taire personne : un avis sans
                  // achat vérifié reste publié, il est simplement moins
                  // appuyé. C'est le badge, pas le silence, qui répond au
                  // faux avis.
                  if (avis.achatVerifie) ...[
                    const SizedBox(width: 6),
                    const _BadgeAchatVerifie(),
                  ],
                ],
              ),
              if (avis.commentaire.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(avis.commentaire),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

class _Poignee extends StatelessWidget {
  const _Poignee();

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: 42,
      height: 4,
      decoration: BoxDecoration(
        color: const Color(0xFFD9DEE8),
        borderRadius: BorderRadius.circular(2),
      ),
    ),
  );
}

/// La répartition des notes, cinq barres de la plus haute à la plus basse.
///
/// La moyenne seule cache la forme de l'opinion : un 4,2 fait de
/// quatre-vingts « 4 » annonce un article régulier, un 4,2 fait de moitié de
/// « 5 » et de moitié de « 3 » annonce une loterie. Avant d'acheter, c'est la
/// seconde information qui compte.
class _Repartition extends StatelessWidget {
  final Map<int, int> repartition;
  final int total;

  const _Repartition({required this.repartition, required this.total});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (var note = 5; note >= 1; note--)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                SizedBox(
                  width: 14,
                  child: Text(
                    '$note',
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.black54,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(
                  Icons.star_rounded,
                  size: 13,
                  color: AppColor.kSecondary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: total == 0 ? 0 : (repartition[note] ?? 0) / total,
                      minHeight: 6,
                      backgroundColor: const Color(0xFFEDF0F8),
                      valueColor: const AlwaysStoppedAnimation(
                        AppColor.kSecondary,
                      ),
                    ),
                  ),
                ),
                SizedBox(
                  width: 28,
                  child: Text(
                    '${repartition[note] ?? 0}',
                    textAlign: TextAlign.right,
                    style: const TextStyle(fontSize: 12, color: Colors.black54),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// « Achat vérifié » : la personne a reçu la marchandise.
///
/// Pour un avis produit, c'est vérifié à l'article près — avoir commandé chez
/// le vendeur ne dit pas qu'on a eu CET article-là, et c'est bien ce que le
/// lecteur veut savoir en lisant « ça taille petit ».
class _BadgeAchatVerifie extends StatelessWidget {
  const _BadgeAchatVerifie();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
    decoration: BoxDecoration(
      color: const Color(0xFFE8F6EE),
      borderRadius: BorderRadius.circular(999),
    ),
    child: const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.verified_rounded, size: 12, color: Color(0xFF1E8E4E)),
        SizedBox(width: 3),
        Text(
          'Achat vérifié',
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w700,
            color: Color(0xFF1E8E4E),
          ),
        ),
      ],
    ),
  );
}

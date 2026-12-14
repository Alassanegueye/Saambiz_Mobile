import 'package:saambiz/core/widgets/barre_pagination.dart';
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/widgets/confirmation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:saambiz/core/theme/app_color.dart';
import 'package:saambiz/core/theme/police.dart';
import 'package:saambiz/core/utils/app_logger.dart';
import 'package:saambiz/core/utils/texte.dart';
import 'package:saambiz/core/widgets/image_reseau.dart';
import 'package:saambiz/core/widgets/messages.dart';
import 'package:saambiz/core/widgets/page_vendeur.dart';
import 'package:saambiz/core/utils/libelle_jour.dart';
import 'package:saambiz/core/widgets/barre_filtres.dart';
import 'package:saambiz/core/widgets/ui_kit.dart';

import '../../../../core/services/socket_service.dart';
import '../../../../core/utils/dates.dart';
import '../../../../injection_container.dart';
import '../../../abonnes/abonnes_page.dart';
import '../../data/repositories/messagerie_repository.dart';
import '../bloc/messagerie_bloc.dart';
import '../bloc/messagerie_event.dart';
import '../bloc/messagerie_state.dart';
import '../filtres_conversations.dart';
import '../widgets/feuille_filtres_conversations.dart';
import 'chat_page.dart';
import '../../data/datasources/messages_site_datasource.dart';
import '../../data/models/message_model.dart';
import '../../../../core/utils/url_externe.dart';

class _C {
  static const white = Color(0xFFFFFFFF);
  static const bg = Color(0xFFF4F5F8);
  static const sub = Color(0xFF5B6C8A);
  static const border = Color(0xFFE3E8F0);
}

/// « Messages » : les messages laissés sur la page Contact du site de la
/// boutique (en tête, ce sont des clients qui attendent une réponse), puis
/// les conversations dans l'application (GET /messages/conversations),
/// rafraîchies en temps réel via l'événement socket `message:new`.
///
/// Côté vendeur, [pourVendeur] ajoute « Nouveau message » : on choisit un
/// client parmi les abonnés de la boutique. Côté client, une conversation
/// s'ouvre depuis la page d'une boutique (bouton « Message »).
class ConversationsPage extends StatelessWidget {
  final bool pourVendeur;
  const ConversationsPage({super.key, this.pourVendeur = false});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => sl<MessagerieBloc>()..add(LoadConversations()),
      child: _ConversationsView(pourVendeur: pourVendeur),
    );
  }
}

class _ConversationsView extends StatefulWidget {
  final bool pourVendeur;
  const _ConversationsView({required this.pourVendeur});
  @override
  State<_ConversationsView> createState() => _ConversationsViewState();
}

class _ConversationsViewState extends State<_ConversationsView> {
  StreamSubscription<Map<String, dynamic>>? _sub;
  final _site = MessagesSiteDataSource(sl());
  List<MessageSite> _messagesSite = const [];

  /// Les réglages tels que l'écran les montre. Le bloc en garde sa copie
  /// pour ses rechargements internes ; celle-ci sert à dessiner les puces,
  /// y compris pendant que la liste suivante arrive.
  FiltresConversations _filtres = const FiltresConversations();

  bool _rechercheOuverte = false;
  Timer? _frappe;

  /// Le nombre de messages non lus de la boîte entière, pas de la page
  /// affichée : c'est ce que l'on veut savoir avant de filtrer. Demandé au
  /// serveur, qui seul le connaît.
  int _nonLuesServeur = 0;

  @override
  void initState() {
    super.initState();
    _chargerSite();
    _chargerNonLus();
    _sub = sl<SocketService>().onNewMessage.listen((_) {
      if (!mounted) return;
      // Sans réglages nommés, le bloc garde ceux en cours : un message qui
      // arrive ne doit pas défaire le filtre posé.
      context.read<MessagerieBloc>().add(LoadConversations());
      _chargerNonLus();
    });
  }

  @override
  void dispose() {
    _frappe?.cancel();
    _sub?.cancel();
    super.dispose();
  }

  /// Le compte des non-lus. Un échec laisse le dernier connu : une pastille
  /// qui disparaît sur une coupure réseau ferait croire à une boîte lue.
  Future<void> _chargerNonLus() async {
    final r = await sl<MessagerieRepository>().nombreNonLus();
    if (!mounted) return;
    r.fold((_) {}, (n) => setState(() => _nonLuesServeur = n));
  }

  /// Un acheteur n'a pas de site : la liste revient vide, et une erreur ici
  /// ne doit pas masquer ses conversations.
  Future<void> _chargerSite() async {
    try {
      final liste = await _site.lister();
      if (mounted) setState(() => _messagesSite = liste);
    } catch (e) {
      logDebug('Messages du site non chargés : $e');
    }
  }

  Future<void> _rafraichir() async {
    context.read<MessagerieBloc>().add(LoadConversations(filtres: _filtres));
    await Future.wait([_chargerSite(), _chargerNonLus()]);
  }

  void _ouvrirMessageSite(MessageSite m) {
    if (!m.lu) {
      setState(() {
        _messagesSite = [
          for (final x in _messagesSite) x.id == m.id ? x.copieLu() : x,
        ];
      });
      _site.marquerLu(m.id).catchError((_) {});
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _C.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (feuille) => _DetailMessageSite(
        message: m,
        onSupprimer: () async {
          // Suppression definitive d'un message laisse par un visiteur du
          // site, sans retour possible : elle se confirme.
          final confirme = await confirmerAction(
            context,
            icone: Icons.delete_outline_rounded,
            titre: 'Supprimer ce message ?',
            message:
                'Il disparaîtra de votre boîte. Cette action est définitive.',
            action: 'Supprimer le message',
          );
          if (!confirme) return;
          if (!feuille.mounted) return;
          Navigator.of(feuille).pop();
          try {
            await _site.supprimer(m.id);
            if (!mounted) return;
            setState(() {
              _messagesSite = _messagesSite.where((x) => x.id != m.id).toList();
            });
            afficherSucces(context, 'Le message a été supprimé.');
          } catch (_) {
            if (!mounted) return;
            afficherErreur(
              context,
              'Suppression impossible. Vérifiez votre connexion.',
            );
          }
        },
      ),
    );
  }

  Future<void> _ouvrirChat(String id, String nom) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatPage(interlocuteurId: id, interlocuteurNom: nom),
      ),
    );
    // Au retour, la conversation qu'on vient d'écrire apparaît en tête.
    if (mounted) context.read<MessagerieBloc>().add(LoadConversations());
  }

  Future<void> _nouveauMessage() async {
    final client = await showModalBottomSheet<Abonne>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const _ChoixClient(),
    );
    if (client != null && mounted) {
      await _ouvrirChat(client.id, client.nomComplet);
    }
  }

  /// Applique de nouveaux réglages et repart de la première page : rester
  /// sur la page quatre d'une liste qui vient de rétrécir n'aurait aucun
  /// sens, et pourrait même ne rien montrer.
  void _appliquer(FiltresConversations filtres) {
    if (filtres == _filtres) return;
    setState(() => _filtres = filtres);
    context.read<MessagerieBloc>().add(LoadConversations(filtres: filtres));
  }

  /// La recherche part après une pause de frappe : une requête par lettre
  /// tapée saturerait le réseau et ferait clignoter la liste.
  void _rechercher(String texte) {
    _frappe?.cancel();
    _frappe = Timer(const Duration(milliseconds: 400), () {
      if (mounted) _appliquer(_filtres.copyWith(recherche: texte));
    });
  }

  Future<void> _ouvrirFiltres() async {
    final choisis = await showModalBottomSheet<FiltresConversations>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FeuilleFiltresConversations(
        filtres: _filtres,
        pourVendeur: widget.pourVendeur,
      ),
    );
    if (choisis != null && mounted) _appliquer(choisis);
  }

  /// Les messages du site qui restent à l'écran une fois les réglages
  /// appliqués.
  ///
  /// Ils viennent d'une autre source que les conversations et le serveur ne
  /// les filtre pas : ce tri-ci se fait donc sur place. C'est sans danger,
  /// parce que cette liste-là arrive entière — elle ne pagine pas.
  List<MessageSite> get _siteFiltres {
    if (!_filtres.actif) return _messagesSite;
    // « Boutiques » exclut ces messages : ils viennent de visiteurs du site.
    if (_filtres.avec == AvecQui.boutiques) return const [];
    final bornes = _filtres.bornes();
    final q = _filtres.recherche.trim().toLowerCase();
    return _messagesSite.where((m) {
      if (_filtres.nonLues && m.lu) return false;
      final d = m.date;
      if (bornes.du != null || bornes.au != null) {
        if (d == null) return false;
        if (bornes.du != null && d.isBefore(bornes.du!)) return false;
        // La borne haute vaut le jour entier, comme côté serveur.
        if (bornes.au != null &&
            !d.isBefore(bornes.au!.add(const Duration(days: 1)))) {
          return false;
        }
      }
      if (q.isNotEmpty) {
        final champs = '${m.nom ?? ''} ${m.contenu}'.toLowerCase();
        if (!champs.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<MessagerieBloc, MessagerieState>(
      listener: (context, state) {
        if (state is MessagerieError) afficherErreur(context, state.message);
      },
      builder: (context, state) {
        final chargee = state is ConversationsLoaded ? state : null;
        final site = _siteFiltres;
        final nonLus =
            (chargee?.conversations.fold<int>(
                  0,
                  (t, c) => t + c.nombreNonLus,
                ) ??
                0) +
            site.where((m) => !m.lu).length;

        return PageVendeur(
          titre: 'Messages',
          // Le compte porte sur ce qui est affiché. Avec un filtre posé, il
          // ne prétend pas parler de la boîte entière.
          sousTitre: _sousTitre(nonLus),
          titreWidget: _rechercheOuverte ? _champRecherche() : null,
          actions: [
            BoutonEnteteVendeur(
              icone: _rechercheOuverte
                  ? Icons.close_rounded
                  : Icons.search_rounded,
              infobulle: _rechercheOuverte
                  ? 'Fermer la recherche'
                  : 'Rechercher',
              onTap: () {
                setState(() => _rechercheOuverte = !_rechercheOuverte);
                if (!_rechercheOuverte && _filtres.recherche.isNotEmpty) {
                  _frappe?.cancel();
                  _appliquer(_filtres.copyWith(recherche: ''));
                }
              },
            ),
            if (widget.pourVendeur)
              BoutonEnteteVendeur(
                icone: Icons.edit_square,
                infobulle: 'Nouveau message',
                principal: true,
                onTap: _nouveauMessage,
              ),
          ],
          corps: _corps(context, state, chargee, site),
        );
      },
    );
  }

  String _sousTitre(int nonLus) {
    if (_filtres.actif) {
      final n =
          _filtres.nombreDeReglages +
          (_filtres.recherche.trim().isEmpty ? 0 : 1);
      return n > 1 ? '$n filtres posés' : 'Liste filtrée';
    }
    if (nonLus == 0) return 'Vous êtes à jour';
    return nonLus > 1 ? '$nonLus non lus' : '1 non lu';
  }

  Widget _corps(
    BuildContext context,
    MessagerieState state,
    ConversationsLoaded? chargee,
    List<MessageSite> site,
  ) {
    final premiereFois =
        state is MessagerieLoading || state is MessagerieInitial;
    if (premiereFois && _messagesSite.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    // La liste n'est jamais arrivée : c'est une panne, pas une boîte vide.
    if (!premiereFois && chargee == null && _messagesSite.isEmpty) {
      return EtatVide(
        icone: Icons.cloud_off_rounded,
        titre: 'Messages indisponibles',
        message: 'Vérifiez votre connexion puis réessayez.',
        action: 'Réessayer',
        onAction: _rafraichir,
      );
    }

    final conversations = chargee?.conversations ?? const <ConversationModel>[];
    return Column(
      children: [
        _BarreFiltresConversations(
          filtres: _filtres,
          nonLues: _nonLuesServeur,
          pourVendeur: widget.pourVendeur,
          onFiltres: _appliquer,
          onOuvrirFeuille: _ouvrirFiltres,
        ),
        SizedBox(
          height: 2,
          child: chargee?.enChargement == true
              ? const LinearProgressIndicator(
                  minHeight: 2,
                  color: AppColor.kPrimary,
                  backgroundColor: AppColor.kLine,
                )
              : null,
        ),
        Expanded(
          child: conversations.isEmpty && site.isEmpty
              ? _vide()
              : _liste(context, chargee, conversations, site),
        ),
      ],
    );
  }

  /// Rien à montrer. Le message dit lequel des deux vides on regarde : une
  /// boîte vraiment vide, ou un filtre qui ne laisse rien passer — sans
  /// quoi quelqu'un qui a filtré sur hier croirait avoir tout perdu.
  Widget _vide() {
    if (_filtres.actif) {
      return Center(
        child: EtatVide(
          icone: Icons.search_off_rounded,
          titre: 'Aucune conversation',
          message: 'Aucune ne correspond à ce que vous cherchez.',
          action: 'Tout afficher',
          onAction: () => _appliquer(_filtres.sansRien),
        ),
      );
    }
    return widget.pourVendeur
        ? EtatVide(
            icone: Icons.chat_bubble_outline_rounded,
            titre: 'Aucun message',
            message:
                'Écrivez à un client abonné à votre boutique : '
                'ses réponses, et les messages laissés sur votre '
                'site, arriveront ici.',
            action: 'Écrire à un client',
            onAction: _nouveauMessage,
          )
        : const EtatVide(
            icone: Icons.chat_bubble_outline_rounded,
            titre: 'Aucune conversation',
            message:
                'Pour écrire à une boutique, ouvrez sa page puis '
                'touchez « Message ».',
          );
  }

  Widget _liste(
    BuildContext context,
    ConversationsLoaded? chargee,
    List<ConversationModel> conversations,
    List<MessageSite> site,
  ) {
    final maintenant = DateTime.now();
    final elements = <Widget>[];

    // Les messages laissés sur le site passent devant : ce sont des gens
    // qui attendent une réponse, et ils ne reviendront pas d'eux-mêmes.
    if (site.isNotEmpty) {
      final nonLus = site.where((m) => !m.lu).length;
      elements.add(
        _TitreSection(
          titre: 'Depuis votre site',
          detail: nonLus > 0 ? '$nonLus non lu${nonLus > 1 ? 's' : ''}' : null,
        ),
      );
      for (final m in site) {
        elements.add(
          _TuileMessageSite(message: m, onTap: () => _ouvrirMessageSite(m)),
        );
      }
    }

    // Groupées par jour, dans l'ordre du serveur (les plus récentes
    // d'abord) : un intertitre à chaque changement de jour, avec le nombre
    // de conversations qu'il couvre sur cette page.
    final groupes = <_GroupeJour>[];
    for (final c in conversations) {
      final date = c.dateDernierMessage;
      final j = date == null
          ? 'Sans date'
          : libelleJour(date, maintenant: maintenant);
      if (groupes.isEmpty || groupes.last.jour != j)
        groupes.add(_GroupeJour(j));
      groupes.last.conversations.add(c);
    }

    for (var i = 0; i < groupes.length; i++) {
      final g = groupes[i];
      elements.add(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: EnteteJour(
            jour: g.jour,
            nombre: g.conversations.length,
            premier: i == 0 && site.isEmpty,
          ),
        ),
      );
      for (final c in g.conversations) {
        elements.add(
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: _TuileConversation(
              conversation: c,
              onTap: () => _ouvrirChat(c.interlocuteurId, c.interlocuteurNom),
            ),
          ),
        );
      }
    }

    // La barre « Précédent / Suivant » ne porte que sur les conversations :
    // les messages laissés sur le site, au-dessus, viennent d'une autre
    // source et ne paginent pas.
    if (chargee != null) {
      elements.add(
        BarrePagination(
          pagination: chargee.pagination,
          onPage: (page) => context.read<MessagerieBloc>().add(
            LoadConversations(page: page, filtres: _filtres),
          ),
        ),
      );
    }

    return RefreshIndicator(
      color: AppColor.kPrimary,
      onRefresh: _rafraichir,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(
          top: 4,
          bottom: 24 + MediaQuery.of(context).viewPadding.bottom,
        ),
        children: elements,
      ),
    );
  }

  Widget _champRecherche() {
    return TextField(
      autofocus: true,
      onChanged: _rechercher,
      cursorColor: AppColor.kSecondary,
      style: const TextStyle(
        fontFamily: kPolice,
        fontSize: 16,
        color: AppColor.kWhite,
      ),
      decoration: InputDecoration(
        hintText: 'Rechercher une conversation',
        hintStyle: TextStyle(
          fontFamily: kPolice,
          color: AppColor.kWhite.withValues(alpha: 0.6),
        ),
        isDense: true,
        filled: true,
        fillColor: AppColor.kWhite.withValues(alpha: 0.12),
        prefixIcon: Icon(
          Icons.search_rounded,
          size: 20,
          color: AppColor.kWhite.withValues(alpha: 0.7),
        ),
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  final String nom;
  final String? photo;

  /// Sur une tuile non lue, le fond est déjà bleu pâle : les initiales se
  /// posent alors sur du blanc, sans quoi la pastille s'y fond.
  final bool surFondTeinte;

  const _Avatar({required this.nom, this.photo, this.surFondTeinte = false});

  @override
  Widget build(BuildContext context) {
    final initiales = Container(
      width: 46,
      height: 46,
      color: surFondTeinte ? AppColor.kWhite : AppColor.kPrimaryLight,
      alignment: Alignment.center,
      child: Text(
        nom.trim().isEmpty ? '?' : initialesDe(nom),
        style: const TextStyle(
          fontFamily: kPolice,
          fontWeight: FontWeight.w700,
          color: AppColor.kPrimary,
        ),
      ),
    );
    // Logo de la boutique (ou photo) ; les initiales tant qu'il n'y en a
    // pas, ou s'il ne se charge pas.
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: 46,
        height: 46,
        child: (photo ?? '').isEmpty
            ? initiales
            : ImageReseau(photo!, fit: BoxFit.cover, repli: initiales),
      ),
    );
  }
}

class _ChoixClient extends StatefulWidget {
  const _ChoixClient();

  @override
  State<_ChoixClient> createState() => _ChoixClientState();
}

class _ChoixClientState extends State<_ChoixClient> {
  late final Future<List<Abonne>> _abonnes = AbonnesService.charger();
  String _filtre = '';

  @override
  Widget build(BuildContext context) {
    final hauteur = MediaQuery.of(context).size.height * 0.75;
    // Le fond de la feuille continue sous le clavier : c'est lui qui se voit
    // derrière ses coins arrondis, et non la page assombrie.
    return Container(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      decoration: const BoxDecoration(
        color: AppColor.kBackground,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SizedBox(
        height: hauteur,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 10),
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColor.kGrayscale20,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
              child: Text(
                'Nouveau message',
                style: TextStyle(
                  fontFamily: kPolice,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                  color: AppColor.kGrayscaleDark100,
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Text(
                'Choisissez un client abonné à votre boutique.',
                style: TextStyle(
                  fontFamily: kPolice,
                  fontSize: 13,
                  color: AppColor.kGrayscale40,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: ChampRecherche(
                indication: 'Rechercher un client',
                surFondClair: true,
                onChanged: (v) =>
                    setState(() => _filtre = v.trim().toLowerCase()),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: FutureBuilder<List<Abonne>>(
                future: _abonnes,
                builder: (context, snap) {
                  if (snap.connectionState != ConnectionState.done) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  if (snap.hasError) {
                    return const EtatVide(
                      compact: true,
                      icone: Icons.cloud_off_rounded,
                      titre: 'Clients indisponibles',
                      message: 'Vérifiez votre connexion puis réessayez.',
                    );
                  }
                  final tous = snap.data ?? const <Abonne>[];
                  if (tous.isEmpty) {
                    return const EtatVide(
                      compact: true,
                      icone: Icons.people_outline_rounded,
                      titre: 'Pas encore d\'abonnés',
                      message:
                          'Les clients qui suivent votre boutique '
                          'apparaîtront ici.',
                    );
                  }
                  final liste = _filtre.isEmpty
                      ? tous
                      : tous
                            .where(
                              (a) =>
                                  a.nomComplet.toLowerCase().contains(_filtre),
                            )
                            .toList();
                  if (liste.isEmpty) {
                    return const EtatVide(
                      compact: true,
                      icone: Icons.search_off_rounded,
                      titre: 'Aucun client trouvé',
                    );
                  }
                  return ListView.builder(
                    padding: EdgeInsets.fromLTRB(
                      8,
                      0,
                      8,
                      16 + MediaQuery.of(context).viewPadding.bottom,
                    ),
                    itemCount: liste.length,
                    itemBuilder: (context, i) {
                      final a = liste[i];
                      return ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        leading: _Avatar(nom: a.nomComplet, photo: a.photo),
                        title: Text(
                          a.nomComplet,
                          style: const TextStyle(
                            fontFamily: kPolice,
                            fontWeight: FontWeight.w700,
                            color: AppColor.kGrayscaleDark100,
                          ),
                        ),
                        subtitle: a.telephone == null
                            ? null
                            : Text(
                                a.telephone!,
                                style: const TextStyle(
                                  fontFamily: kPolice,
                                  fontSize: 12.5,
                                  color: AppColor.kGrayscale40,
                                ),
                              ),
                        trailing: const Icon(
                          Icons.send_rounded,
                          size: 20,
                          color: AppColor.kPrimaryMedium,
                        ),
                        onTap: () => Navigator.of(context).pop(a),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TitreSection extends StatelessWidget {
  final String titre;
  final String? detail;
  const _TitreSection({required this.titre, this.detail});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
      child: Row(
        children: [
          Text(
            titre,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: _C.sub,
            ),
          ),
          if (detail != null) ...[
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: AppColor.kPrimaryLight,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                detail!,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: AppColor.kPrimary,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Un message du site dans la liste : l'auteur, le début du message, la date.
class _TuileMessageSite extends StatelessWidget {
  final MessageSite message;
  final VoidCallback onTap;
  const _TuileMessageSite({required this.message, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final m = message;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Material(
        color: _C.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: m.lu
                    ? _C.border
                    : AppColor.kPrimary.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: AppColor.kPrimaryLight,
                  child: const Icon(
                    Icons.language_rounded,
                    size: 20,
                    color: AppColor.kPrimary,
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
                              m.auteur,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: m.lu
                                    ? FontWeight.w600
                                    : FontWeight.w800,
                                fontSize: 15,
                              ),
                            ),
                          ),
                          if (m.date != null)
                            Text(
                              _quand(m.date!),
                              style: const TextStyle(
                                fontSize: 11,
                                color: _C.sub,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        m.contenu,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.35,
                          color: m.lu ? _C.sub : const Color(0xFF1E2A44),
                        ),
                      ),
                    ],
                  ),
                ),
                if (!m.lu) ...[
                  const SizedBox(width: 8),
                  Container(
                    margin: const EdgeInsets.only(top: 6),
                    width: 9,
                    height: 9,
                    decoration: const BoxDecoration(
                      color: AppColor.kPrimary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Aujourd'hui : l'heure ; sinon : la date.
String _quand(DateTime d) {
  final maintenant = DateTime.now();
  final memeJour =
      d.year == maintenant.year &&
      d.month == maintenant.month &&
      d.day == maintenant.day;
  return memeJour ? heureCourte.format(d) : dateCourte.format(d);
}

/// Le message en entier, et les deux façons de répondre au visiteur.
class _DetailMessageSite extends StatelessWidget {
  final MessageSite message;
  final VoidCallback onSupprimer;
  const _DetailMessageSite({required this.message, required this.onSupprimer});

  Future<void> _ouvrir(BuildContext context, String url) async {
    final ok = await UrlExterne.lancer(url);
    if (!ok && context.mounted) {
      afficherErreur(context, 'Impossible d\'ouvrir ce lien sur cet appareil.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final m = message;
    final chiffres = m.telephone.replaceAll(RegExp(r'\D'), '');
    final texte = Uri.encodeComponent(
      'Bonjour${(m.nom ?? '').trim().isEmpty ? '' : ' ${m.nom!.trim()}'}, '
      'merci pour votre message sur notre site. ',
    );
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: _C.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              m.auteur,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 2),
            Text(
              [
                m.telephone,
                if (m.date != null) dateEtHeure.format(m.date!),
              ].join('  ·  '),
              style: const TextStyle(fontSize: 13, color: _C.sub),
            ),
            const SizedBox(height: 14),
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.4,
              ),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _C.bg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    m.contenu,
                    style: const TextStyle(fontSize: 15, height: 1.45),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () =>
                    _ouvrir(context, 'https://wa.me/$chiffres?text=$texte'),
                icon: const Icon(Icons.chat_rounded, size: 19),
                label: const Text('Répondre sur WhatsApp'),
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF1FA855),
                  foregroundColor: _C.white,
                  minimumSize: const Size.fromHeight(50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _ouvrir(context, 'tel:+$chiffres'),
                    icon: const Icon(Icons.phone_rounded, size: 18),
                    label: const Text('Appeler'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: onSupprimer,
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: const Text('Supprimer'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red.shade700,
                      minimumSize: const Size.fromHeight(48),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Un jour de la liste, et les conversations qu'il porte.
class _GroupeJour {
  final String jour;
  final List<ConversationModel> conversations = [];
  _GroupeJour(this.jour);
}

/// La rangée de puces au-dessus de la liste.
///
/// Deux étages : les réglages que l'on pose d'un appui, puis ceux déjà
/// posés, que l'on retire d'un appui sur la croix. Un réglage ne paraît au
/// second étage que si le premier ne le montre pas déjà.
class _BarreFiltresConversations extends StatelessWidget {
  final FiltresConversations filtres;
  final int nonLues;
  final bool pourVendeur;
  final ValueChanged<FiltresConversations> onFiltres;
  final VoidCallback onOuvrirFeuille;

  const _BarreFiltresConversations({
    required this.filtres,
    required this.nonLues,
    required this.pourVendeur,
    required this.onFiltres,
    required this.onOuvrirFeuille,
  });

  @override
  Widget build(BuildContext context) {
    // « Boutiques » est la seule mise en avant côté acheteur : il n'a pas
    // de clients, et la puce ne lui dirait rien.
    final rapide = AvecQui.boutiques;

    final actives = <Widget>[
      if (filtres.libellePeriode != null)
        PuceActive(
          libelle: filtres.libellePeriode!,
          icone: Icons.calendar_today_rounded,
          onRetirer: () => onFiltres(
            filtres.copyWith(
              periode: PeriodeConversations.toutes,
              du: null,
              au: null,
            ),
          ),
        ),
      if (filtres.avec != AvecQui.tous && filtres.avec != rapide)
        PuceActive(
          libelle: filtres.avec.libelle,
          onRetirer: () => onFiltres(filtres.copyWith(avec: AvecQui.tous)),
        ),
      if (filtres.recherche.trim().isNotEmpty)
        PuceActive(
          libelle: '« ${filtres.recherche.trim()} »',
          onRetirer: () => onFiltres(filtres.copyWith(recherche: '')),
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 50,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            children: [
              BoutonFeuilleFiltres(
                reglages: filtres.nombreDeReglages,
                onTap: onOuvrirFeuille,
              ),
              const SizedBox(width: 8),
              PuceFiltre(
                libelle: 'Toutes',
                active: !filtres.nonLues && filtres.avec == AvecQui.tous,
                onTap: () => onFiltres(
                  filtres.copyWith(nonLues: false, avec: AvecQui.tous),
                ),
              ),
              const SizedBox(width: 8),
              PuceCompte(
                libelle: 'Non lues',
                active: filtres.nonLues,
                nombre: nonLues,
                onTap: () =>
                    onFiltres(filtres.copyWith(nonLues: !filtres.nonLues)),
              ),
              const SizedBox(width: 8),
              PuceFiltre(
                libelle: rapide.libelle,
                active: filtres.avec == rapide,
                onTap: () => onFiltres(
                  filtres.copyWith(
                    avec: filtres.avec == rapide ? AvecQui.tous : rapide,
                  ),
                ),
              ),
            ],
          ),
        ),
        // « Tout effacer » paraît dès qu'un réglage est posé, même quand il
        // n'a pas de puce à lui : c'est la seule façon de tout défaire d'un
        // appui quand la liste revient vide.
        if (filtres.actif)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ...actives,
                TextButton(
                  onPressed: () => onFiltres(filtres.sansRien),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 30),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text(
                    'Tout effacer',
                    style: TextStyle(
                      fontFamily: kPolice,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: AppColor.kSecondaryDark,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Une conversation dans la liste.
///
/// Une non lue se distingue de trois façons à la fois — fond teinté, liséré
/// marine, texte plus gras — plutôt que par la seule pastille : au soleil,
/// sur un écran de téléphone, une pastille seule se rate.
class _TuileConversation extends StatelessWidget {
  final ConversationModel conversation;
  final VoidCallback onTap;

  const _TuileConversation({required this.conversation, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final c = conversation;
    final nonLu = c.nombreNonLus > 0;
    return Material(
      color: nonLu ? AppColor.kPrimaryLight : AppColor.kWhite,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: nonLu ? AppColor.kPrimaryBorder : AppColor.kLine,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Le liséré ne tient pas lieu d'information à lui seul : il
              // redouble le fond et la pastille.
              Container(
                width: 3,
                color: nonLu ? AppColor.kPrimary : AppColor.kWhite,
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      _Avatar(
                        nom: c.interlocuteurNom,
                        photo: c.interlocuteurPhoto,
                        surFondTeinte: nonLu,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.baseline,
                              textBaseline: TextBaseline.alphabetic,
                              children: [
                                Expanded(
                                  child: Text(
                                    c.interlocuteurNom,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: kPolice,
                                      fontSize: 14.5,
                                      fontWeight: nonLu
                                          ? FontWeight.w800
                                          : FontWeight.w700,
                                      color: AppColor.kGrayscaleDark100,
                                    ),
                                  ),
                                ),
                                if (c.dateDernierMessage != null) ...[
                                  const SizedBox(width: 6),
                                  Text(
                                    heureCourte.format(c.dateDernierMessage!),
                                    style: const TextStyle(
                                      fontFamily: kPolice,
                                      fontSize: 11,
                                      color: _C.sub,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                // « Vous : » dit qui a écrit en dernier.
                                // Sans cela, une conversation où l'on a
                                // répondu se lit comme un message reçu.
                                if (c.envoyeParMoi) ...[
                                  const Icon(
                                    Icons.check_rounded,
                                    size: 13,
                                    color: AppColor.kGrayscale30,
                                  ),
                                  const SizedBox(width: 4),
                                ],
                                Expanded(
                                  child: Text(
                                    c.envoyeParMoi
                                        ? 'Vous : ${c.dernierMessage}'
                                        : c.dernierMessage,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: kPolice,
                                      fontSize: 12.5,
                                      fontWeight: nonLu
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                      color: nonLu
                                          ? AppColor.kGrayscaleDark100
                                          : AppColor.kGrayscale40,
                                    ),
                                  ),
                                ),
                                if (nonLu) ...[
                                  const SizedBox(width: 8),
                                  Container(
                                    constraints: const BoxConstraints(
                                      minWidth: 20,
                                    ),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColor.kPrimary,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      '${c.nombreNonLus}',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontFamily: kPolice,
                                        color: AppColor.kWhite,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

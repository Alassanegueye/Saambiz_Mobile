import 'package:saambiz/core/widgets/messages.dart';
import 'package:saambiz/core/theme/app_color.dart';
import 'package:saambiz/core/widgets/ui_kit.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import '../../../../core/widgets/page_vendeur.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/police.dart';
import '../../../../injection_container.dart';
import '../../../home/domain/entities/notification_model.dart';
import '../../../../core/routes/app_router.dart';
import '../../../../core/widgets/barre_pagination.dart';
import '../../../abonnement/presentation/pages/mon_abonnement_page.dart';
import '../../../catalogue/presentation/pages/boutique_publique_page.dart';
import '../../../commande/data/datasources/commande_remote_datasource.dart';
import '../../../commande/data/models/commande_model.dart'
    show kStatutCommandeLabels;
import '../../../commande/presentation/pages/commande_detail_page.dart'
    show CommandeDetailArgs;
import '../../../commande/presentation/widgets/commande_card.dart'
    show couleurStatutCommande;
import '../destination_notification.dart';
import '../filtres_notifications.dart';
import '../widgets/feuille_filtres_notifications.dart';
import '../../../messagerie/presentation/pages/chat_page.dart';
import '../../../messagerie/presentation/pages/conversations_page.dart';
import '../../../../core/services/socket_service.dart';
import '../bloc/notifications_bloc.dart';
import '../bloc/notifications_event.dart';
import '../bloc/notifications_state.dart';
import '../../../certification/certification_page.dart';
import '../../../vendeur/presentation/pages/mes_produits_page.dart';
import '../../../boutique/presentation/pages/ma_boutique_page.dart';
import '../../../abonnes/abonnes_page.dart';
import '../../../signalements/presentation/pages/mes_signalements_page.dart';

class _C {
  static const sub = Color(0xFF5B6C8A);
}

/// Notifications (GET /notifications), mises à jour en temps réel via
/// l'événement socket `notification:new`.
class NotificationsPage extends StatelessWidget {
  /// Espace vendeur : la messagerie s'ouvre côté vendeur.
  final bool pourVendeur;
  const NotificationsPage({super.key, this.pourVendeur = false});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => sl<NotificationsBloc>()..add(LoadNotifications()),
      child: _NotificationsView(pourVendeur: pourVendeur),
    );
  }
}

class _NotificationsView extends StatefulWidget {
  final bool pourVendeur;
  const _NotificationsView({required this.pourVendeur});
  @override
  State<_NotificationsView> createState() => _NotificationsViewState();
}

class _NotificationsViewState extends State<_NotificationsView> {
  StreamSubscription<Map<String, dynamic>>? _sub;

  /// Les réglages tels que l'écran les montre. Le bloc en garde sa copie
  /// pour ses rechargements internes ; celle-ci sert à dessiner les puces,
  /// y compris pendant que la liste suivante arrive.
  FiltresNotifications _filtres = const FiltresNotifications();

  bool _rechercheOuverte = false;
  Timer? _frappe;

  @override
  void initState() {
    super.initState();
    _sub = sl<SocketService>().onNewNotification.listen((data) {
      if (mounted) {
        context.read<NotificationsBloc>().add(NotificationRecueTempsReel(data));
      }
    });
  }

  @override
  void dispose() {
    _frappe?.cancel();
    _sub?.cancel();
    super.dispose();
  }

  /// Une notification en cours d'ouverture : la fiche d'une commande demande
  /// un aller-retour au serveur, et deux appuis ne doivent pas ouvrir deux
  /// écrans.
  String? _enOuverture;

  /// Applique de nouveaux réglages et repart de la première page : rester
  /// sur la page quatre d'une liste qui vient de rétrécir n'aurait aucun
  /// sens, et pourrait même ne rien montrer.
  void _appliquer(FiltresNotifications filtres) {
    if (filtres == _filtres) return;
    setState(() => _filtres = filtres);
    context.read<NotificationsBloc>().add(
      LoadNotifications(filtres: filtres),
    );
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
    final choisis = await showModalBottomSheet<FiltresNotifications>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FeuilleFiltresNotifications(filtres: _filtres),
    );
    if (choisis != null && mounted) _appliquer(choisis);
  }

  /// Toucher une notification la marque comme lue et ouvre l'écran qu'elle
  /// annonce : la commande concernée, la boutique qui publie, l'abonnement,
  /// ou la conversation. Voir `destinationNotification` pour la règle.
  Future<void> _ouvrir(NotificationModel n) async {
    if (_enOuverture != null) return;
    if (!n.lue) {
      context.read<NotificationsBloc>().add(MarquerNotificationLue(n.id));
    }

    final destination = destinationNotification(n);
    final navigateur = Navigator.of(context);

    switch (destination.cible) {
      case CibleNotification.commande:
        // La notification ne porte que l'identifiant ; la fiche attend la
        // commande entière. On la lit, en montrant que quelque chose se passe.
        setState(() => _enOuverture = n.id);
        try {
          final commande = await sl<CommandeRemoteDataSource>().getCommande(
            destination.id!,
          );
          if (!mounted) return;
          navigateur.pushNamed(
            AppRouter.commandeDetailRoute,
            arguments: CommandeDetailArgs(
              commande,
              isVendeur: widget.pourVendeur,
            ),
          );
        } catch (_) {
          // Commande supprimee, ou reseau coupe : le dire, et ne pas bouger.
          if (mounted) {
            afficherErreur(context, 'Cette commande n’est plus accessible.');
          }
        } finally {
          if (mounted) setState(() => _enOuverture = null);
        }

      case CibleNotification.boutique:
        navigateur.push(
          MaterialPageRoute(
            builder: (_) => BoutiquePubliquePage(boutiqueId: destination.id!),
          ),
        );

      case CibleNotification.abonnement:
        navigateur.push(
          MaterialPageRoute(builder: (_) => const MonAbonnementPage()),
        );

      case CibleNotification.mesProduits:
        navigateur.push(
          MaterialPageRoute(builder: (_) => const MesProduitsPage()),
        );

      case CibleNotification.maBoutique:
        navigateur.push(
          MaterialPageRoute(builder: (_) => const MaBoutiquePage()),
        );

      case CibleNotification.abonnes:
        navigateur.push(MaterialPageRoute(builder: (_) => const AbonnesPage()));

      case CibleNotification.mesSignalements:
        navigateur.push(
          MaterialPageRoute(builder: (_) => const MesSignalementsPage()),
        );

      case CibleNotification.certification:
        // L'écran où le vendeur lit la décision et, s'il a été refusé,
        // renvoie ses photos — ce que la notification lui dit de faire.
        navigateur.push(
          MaterialPageRoute(builder: (_) => const CertificationPage()),
        );

      case CibleNotification.conversation:
        navigateur.push(
          MaterialPageRoute(
            builder: (_) => ChatPage(
              interlocuteurId: destination.id!,
              interlocuteurNom: n.interlocuteurNom.isNotEmpty
                  ? n.interlocuteurNom
                  : n.titre,
            ),
          ),
        );

      case CibleNotification.messagerie:
        navigateur.push(
          MaterialPageRoute(
            builder: (_) => ConversationsPage(pourVendeur: widget.pourVendeur),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<NotificationsBloc, NotificationsState>(
      listener: (context, state) {
        if (state is NotificationsError) {
          afficherErreur(context, state.message);
        } else if (state is NotificationsLoaded && state.succes != null) {
          afficherSucces(context, state.succes!);
        }
      },
      builder: (context, state) {
        final charge = state is NotificationsLoaded ? state : null;
        final nonLues = charge?.nonLues ?? 0;
        return PageVendeur(
          titre: 'Notifications',
          sousTitre: switch (nonLues) {
            0 => 'Vous êtes à jour',
            1 => '1 non lue',
            _ => '$nonLues non lues',
          },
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
            if (nonLues > 0)
              BoutonEnteteVendeur(
                icone: Icons.done_all_rounded,
                infobulle: 'Tout marquer comme lu',
                onTap: () =>
                    context.read<NotificationsBloc>().add(MarquerToutesLues()),
              ),
          ],
          corps: _corps(context, state),
        );
      },
    );
  }

  Widget _corps(BuildContext context, NotificationsState state) {
    if (state is NotificationsLoading || state is NotificationsInitial) {
      return const Center(child: CircularProgressIndicator());
    }
    if (state is! NotificationsLoaded) return const SizedBox.shrink();

    return Column(
      children: [
        _BarreFiltres(
          filtres: _filtres,
          nonLues: state.nonLues,
          onFiltres: _appliquer,
          onOuvrirFeuille: _ouvrirFiltres,
        ),
        SizedBox(
          height: 2,
          child: state.enChargement
              ? const LinearProgressIndicator(
                  minHeight: 2,
                  color: AppColor.kPrimary,
                  backgroundColor: AppColor.kLine,
                )
              : null,
        ),
        Expanded(
          child: state.notifications.isEmpty
              ? _vide(context)
              : _liste(context, state),
        ),
      ],
    );
  }

  /// Rien à montrer. Le message dit lequel des deux vides on regarde : une
  /// boîte vraiment vide, ou un filtre qui ne laisse rien passer — sans
  /// quoi quelqu'un qui a filtré sur hier croirait avoir tout perdu.
  Widget _vide(BuildContext context) {
    if (!_filtres.actif) {
      return const Center(
        child: EtatVide(
          icone: Icons.notifications_none_rounded,
          titre: 'Aucune notification',
          message: 'Vos commandes et vos alertes apparaîtront ici.',
        ),
      );
    }
    return Center(
      child: EtatVide(
        icone: Icons.filter_alt_off_rounded,
        titre: 'Rien pour ces filtres',
        message: 'Aucune notification ne correspond à ce que vous cherchez.',
        action: 'Tout effacer',
        onAction: () {
          _frappe?.cancel();
          setState(() => _rechercheOuverte = false);
          _appliquer(_filtres.sansRien);
        },
      ),
    );
  }

  Widget _liste(BuildContext context, NotificationsLoaded state) {
    // Groupées par jour, dans l'ordre du serveur (les plus récentes
    // d'abord) : un titre à chaque changement de jour, avec le nombre de
    // lignes qu'il couvre sur cette page.
    final maintenant = DateTime.now();
    final groupes = <_GroupeJour>[];
    for (final n in state.notifications) {
      final j = libelleJourNotification(n.date, maintenant: maintenant);
      if (groupes.isEmpty || groupes.last.jour != j) {
        groupes.add(_GroupeJour(j));
      }
      groupes.last.notifications.add(n);
    }

    // Un intertitre et ses lignes, mis à plat ; +1 pour la barre
    // « Précédent / Suivant » en pied de liste.
    final lignes = <Object>[];
    for (final g in groupes) {
      lignes.add(g);
      lignes.addAll(g.notifications);
    }

    return RefreshIndicator(
      color: AppColor.kPrimary,
      onRefresh: () async => context.read<NotificationsBloc>().add(
        LoadNotifications(page: state.pagination.page, filtres: _filtres),
      ),
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        itemCount: lignes.length + 1,
        itemBuilder: (context, i) {
          if (i == lignes.length) {
            return BarrePagination(
              pagination: state.pagination,
              onPage: (page) => context.read<NotificationsBloc>().add(
                LoadNotifications(page: page, filtres: _filtres),
              ),
            );
          }
          final ligne = lignes[i];
          if (ligne is _GroupeJour) {
            return _EnteteJour(
              jour: ligne.jour,
              nombre: ligne.notifications.length,
              premier: i == 0,
            );
          }
          final n = ligne as NotificationModel;
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _LigneNotification(
              notification: n,
              maintenant: maintenant,
              // Ouvrir une commande demande un aller-retour au
              // serveur : sans ce signe, l'appui semble perdu.
              enOuverture: _enOuverture == n.id,
              onTap: () => _ouvrir(n),
            ),
          );
        },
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
        hintText: 'Rechercher une notification',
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

/// Les notifications d'un même jour, sous leur intertitre.
class _GroupeJour {
  final String jour;
  final List<NotificationModel> notifications = [];
  _GroupeJour(this.jour);
}

/// Les deux rangées sous l'en-tête : les filtres rapides, puis ce qui est
/// posé.
///
/// La première ne bouge jamais — on doit pouvoir revenir en arrière d'un
/// appui, même quand le résultat est vide. La seconde n'apparaît que
/// lorsqu'un réglage est actif, et chaque puce s'y retire d'une croix.
class _BarreFiltres extends StatelessWidget {
  final FiltresNotifications filtres;
  final int nonLues;
  final ValueChanged<FiltresNotifications> onFiltres;
  final VoidCallback onOuvrirFeuille;

  const _BarreFiltres({
    required this.filtres,
    required this.nonLues,
    required this.onFiltres,
    required this.onOuvrirFeuille,
  });

  /// Les types mis en avant dans la rangée. Les autres restent dans la
  /// feuille : quatre puces tiennent à l'écran, sept non.
  static const _rapides = [
    TypeNotification.commande,
    TypeNotification.promotion,
    TypeNotification.nouveauProduit,
  ];

  @override
  Widget build(BuildContext context) {
    // Seulement ce que la rangée du dessus ne montre pas déjà : « Non lues »
    // et les trois types rapides s'y retirent d'un second appui, et les
    // répéter ici ferait deux fois le même réglage à l'écran.
    final actives = <Widget>[
      if (filtres.libellePeriode != null)
        _PuceActive(
          libelle: filtres.libellePeriode!,
          icone: Icons.calendar_today_rounded,
          onRetirer: () => onFiltres(
            filtres.copyWith(
              periode: PeriodeNotifications.toutes,
              du: null,
              au: null,
            ),
          ),
        ),
      if (filtres.type != TypeNotification.tous &&
          !_rapides.contains(filtres.type))
        _PuceActive(
          libelle: filtres.type.libelle,
          onRetirer: () =>
              onFiltres(filtres.copyWith(type: TypeNotification.tous)),
        ),
      if (filtres.recherche.trim().isNotEmpty)
        _PuceActive(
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
              _BoutonFeuille(
                reglages: filtres.nombreDeReglages,
                onTap: onOuvrirFeuille,
              ),
              const SizedBox(width: 8),
              PuceFiltre(
                libelle: 'Toutes',
                active: !filtres.nonLues && filtres.type == TypeNotification.tous,
                onTap: () => onFiltres(
                  filtres.copyWith(
                    nonLues: false,
                    type: TypeNotification.tous,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _PuceNonLues(
                active: filtres.nonLues,
                nombre: nonLues,
                onTap: () => onFiltres(filtres.copyWith(nonLues: !filtres.nonLues)),
              ),
              for (final t in _rapides) ...[
                const SizedBox(width: 8),
                PuceFiltre(
                  libelle: t.libelle,
                  active: filtres.type == t,
                  onTap: () => onFiltres(
                    filtres.copyWith(
                      type: filtres.type == t ? TypeNotification.tous : t,
                    ),
                  ),
                ),
              ],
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

/// Le bouton qui ouvre la feuille, avec le nombre de réglages posés.
class _BoutonFeuille extends StatelessWidget {
  final int reglages;
  final VoidCallback onTap;
  const _BoutonFeuille({required this.reglages, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final pose = reglages > 0;
    return Material(
      color: pose ? AppColor.kPrimary : AppColor.kWhite,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: pose ? AppColor.kPrimary : AppColor.kGrayscale20,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.tune_rounded,
                size: 16,
                color: pose ? AppColor.kSecondary : AppColor.kPrimary,
              ),
              const SizedBox(width: 6),
              Text(
                'Filtrer',
                style: TextStyle(
                  fontFamily: kPolice,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: pose ? AppColor.kWhite : AppColor.kGrayscaleDark100,
                ),
              ),
              if (pose) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: AppColor.kSecondary,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$reglages',
                    style: const TextStyle(
                      fontFamily: kPolice,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: AppColor.kPrimary,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// « Non lues », avec le compte du serveur en pastille.
class _PuceNonLues extends StatelessWidget {
  final bool active;
  final int nombre;
  final VoidCallback onTap;
  const _PuceNonLues({
    required this.active,
    required this.nombre,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active ? AppColor.kPrimary : AppColor.kWhite,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: active ? AppColor.kPrimary : AppColor.kGrayscale20,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Non lues',
                style: TextStyle(
                  fontFamily: kPolice,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: active ? AppColor.kWhite : AppColor.kGrayscaleDark100,
                ),
              ),
              if (nombre > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: active ? AppColor.kSecondary : AppColor.kPrimaryLight,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$nombre',
                    style: const TextStyle(
                      fontFamily: kPolice,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: AppColor.kPrimary,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Un réglage posé, qu'on retire d'un appui sur la croix.
class _PuceActive extends StatelessWidget {
  final String libelle;
  final IconData? icone;
  final VoidCallback onRetirer;
  const _PuceActive({
    required this.libelle,
    required this.onRetirer,
    this.icone,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColor.kPrimary,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onRetirer,
        borderRadius: BorderRadius.circular(999),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 8, 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icone != null) ...[
                Icon(icone, size: 13, color: AppColor.kSecondary),
                const SizedBox(width: 5),
              ],
              Text(
                libelle,
                style: const TextStyle(
                  fontFamily: kPolice,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColor.kWhite,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.close_rounded, size: 14, color: AppColor.kWhite),
            ],
          ),
        ),
      ),
    );
  }
}

/// L'intertitre d'un jour : le jour, un filet, le nombre de lignes.
class _EnteteJour extends StatelessWidget {
  final String jour;
  final int nombre;
  final bool premier;
  const _EnteteJour({
    required this.jour,
    required this.nombre,
    required this.premier,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(4, premier ? 10 : 20, 4, 10),
      child: Row(
        children: [
          Text(
            jour.toUpperCase(),
            style: const TextStyle(
              fontFamily: kPolice,
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.4,
              color: AppColor.kGrayscale40,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(child: Divider(height: 1, color: AppColor.kLine)),
          const SizedBox(width: 10),
          Text(
            '$nombre',
            style: const TextStyle(
              fontFamily: kPolice,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: AppColor.kGrayscale30,
            ),
          ),
        ],
      ),
    );
  }
}

const _joursFr = [
  'Lundi',
  'Mardi',
  'Mercredi',
  'Jeudi',
  'Vendredi',
  'Samedi',
  'Dimanche',
];

const _moisFr = [
  'janv.',
  'févr.',
  'mars',
  'avr.',
  'mai',
  'juin',
  'juil.',
  'août',
  'sept.',
  'oct.',
  'nov.',
  'déc.',
];

/// Le jour d'une notification, pour les titres de groupe.
///
/// La date est écrite en clair, et non plus seulement « Cette semaine » :
/// l'écran se filtre maintenant par période, et un intertitre qui ne dit pas
/// de quel jour il parle ne permet pas de vérifier ce qu'on a demandé.
///
/// Les noms sont écrits ici plutôt que pris à `DateFormat` : l'application
/// ne charge pas les données de localisation françaises, et `EEEE` rendrait
/// « Wednesday ».
String libelleJourNotification(DateTime date, {DateTime? maintenant}) {
  final m = maintenant ?? DateTime.now();
  final d = date.toLocal();
  final jour = DateTime(d.year, d.month, d.day);
  final ecart = DateTime(m.year, m.month, m.day).difference(jour).inDays;
  final quantieme = '${d.day} ${_moisFr[d.month - 1]}';
  // L'année n'est écrite que lorsqu'elle n'est pas celle en cours : la
  // porter partout alourdirait chaque intertitre pour rien.
  final annee = d.year == m.year ? '' : ' ${d.year}';
  if (ecart <= 0) return 'Aujourd’hui · $quantieme$annee';
  if (ecart == 1) return 'Hier · $quantieme$annee';
  return '${_joursFr[jour.weekday - 1]} $quantieme$annee';
}

/// L'icône et la couleur d'une notification, d'après ce qu'elle annonce.
/// Le type passe avant le reste, comme pour l'écran à ouvrir : une
/// notification de commande qui nomme un interlocuteur reste une commande.
({IconData icone, Color couleur}) apparenceNotification(NotificationModel n) {
  switch (n.type) {
    case 'commande':
      return (icone: Icons.receipt_long_rounded, couleur: AppColor.kPrimary);
    case 'promotion':
      return (
        icone: Icons.local_offer_rounded,
        couleur: AppColor.kSecondaryDark,
      );
    case 'nouveau_produit':
      return (
        icone: Icons.new_releases_rounded,
        couleur: AppColor.kPrimaryMedium,
      );
    case 'abonnement':
      return (
        icone: Icons.workspace_premium_rounded,
        couleur: AppColor.kSecondaryDark,
      );
    case 'panier':
      return (
        icone: Icons.shopping_cart_rounded,
        couleur: AppColor.kPrimaryMedium,
      );
  }
  if (n.interlocuteurId != null) {
    return (icone: Icons.chat_bubble_rounded, couleur: AppColor.kSucces);
  }
  return (icone: Icons.notifications_rounded, couleur: AppColor.kGrayscale60);
}

/// Une notification : icône du type, titre, message, heure ; fond teinté,
/// liséré et point tant qu'elle n'est pas lue.
class _LigneNotification extends StatelessWidget {
  final NotificationModel notification;
  final DateTime maintenant;
  final bool enOuverture;
  final VoidCallback onTap;
  const _LigneNotification({
    required this.notification,
    required this.maintenant,
    required this.enOuverture,
    required this.onTap,
  });

  String _heure() {
    final d = notification.date.toLocal();
    final ecart = maintenant.difference(d);
    final memeJour =
        DateTime(d.year, d.month, d.day) ==
        DateTime(maintenant.year, maintenant.month, maintenant.day);
    if (memeJour) {
      if (ecart.inMinutes < 1) return 'À l’instant';
      if (ecart.inMinutes < 60) return 'Il y a ${ecart.inMinutes} min';
      return 'Il y a ${ecart.inHours} h';
    }
    // Le jour est déjà porté par l'intertitre : ici, l'heure suffit.
    return '${d.hour.toString().padLeft(2, '0')}:'
        '${d.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final n = notification;
    final a = apparenceNotification(n);
    final statut = kStatutCommandeLabels[n.statut];
    final etiquettes = <Widget>[
      if (n.reference.isNotEmpty)
        _Etiquette(
          texte: n.reference,
          couleur: AppColor.kPrimary,
          fond: n.lue ? AppColor.kPrimaryLight : AppColor.kWhite,
        ),
      if (statut != null)
        _Etiquette(
          texte: statut,
          couleur: couleurStatutCommande(n.statut),
          fond: couleurStatutCommande(n.statut).withValues(alpha: 0.10),
        ),
    ];

    return Material(
      color: n.lue ? AppColor.kWhite : AppColor.kPrimaryLight,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: n.lue ? AppColor.kLine : Colors.transparent),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Le liséré marine : ce qui distingue une non lue de loin,
              // avant même de lire le titre.
              Container(
                width: 3,
                color: n.lue ? Colors.transparent : AppColor.kPrimary,
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 13, 14, 13),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: n.lue
                              ? a.couleur.withValues(alpha: 0.10)
                              : AppColor.kWhite,
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: enOuverture
                            ? SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: a.couleur,
                                ),
                              )
                            : Icon(a.icone, size: 20, color: a.couleur),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Text(
                                    n.titre,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: kPolice,
                                      fontSize: 14.5,
                                      color: AppColor.kGrayscaleDark100,
                                      fontWeight: n.lue
                                          ? FontWeight.w600
                                          : FontWeight.w800,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  _heure(),
                                  style: const TextStyle(
                                    fontFamily: kPolice,
                                    fontSize: 11.5,
                                    color: _C.sub,
                                  ),
                                ),
                                // La pastille est ici, et non en bas de la
                                // carte : en bas, elle prenait la place des
                                // étiquettes et tronquait la référence de
                                // commande en « CMD-2026… ».
                                if (!n.lue) ...[
                                  const SizedBox(width: 7),
                                  Container(
                                    width: 8,
                                    height: 8,
                                    margin: const EdgeInsets.only(top: 4),
                                    decoration: const BoxDecoration(
                                      color: AppColor.kPrimary,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              n.message,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: kPolice,
                                fontSize: 13,
                                height: 1.35,
                                color: _C.sub,
                              ),
                            ),
                            if (etiquettes.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              // Un Wrap et non une Row : deux étiquettes
                              // longues passent à la ligne au lieu d'être
                              // rognées.
                              Wrap(
                                spacing: 6,
                                runSpacing: 6,
                                children: etiquettes,
                              ),
                            ],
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

/// Une petite étiquette sous le message : référence de commande, statut.
class _Etiquette extends StatelessWidget {
  final String texte;
  final Color couleur;
  final Color fond;
  const _Etiquette({
    required this.texte,
    required this.couleur,
    required this.fond,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: fond,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Text(
        texte,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: kPolice,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: couleur,
        ),
      ),
    );
  }
}

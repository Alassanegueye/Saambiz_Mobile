import 'package:saambiz/core/services/fcm_service.dart';
import 'package:saambiz/core/widgets/onglets_conserves.dart';
import 'package:flutter/material.dart';
import 'package:saambiz/features/auth/domain/entities/user.dart';

import '../../../../../core/theme/app_color.dart';
import '../../../../../core/widgets/barre_navigation_verre.dart';
import '../../../../../core/widgets/page_vendeur.dart';
import 'accueil_boutiques_page.dart';
import 'profil_page.dart';
import 'guest_profil_page.dart';
import '../../../../commande/presentation/pages/mes_commandes_page.dart';
import '../../../../../injection_container.dart';
import '../../../../commande/data/services/panier_service.dart';
import '../../../../commande/presentation/pages/panier_page.dart';
import '../../../../catalogue/presentation/pages/categories_page.dart';
import '../../../../../core/routes/app_router.dart';
import '../../../../../core/widgets/ui_kit.dart';

/// Onglet demandé depuis une page fille (« Découvrir les boutiques » d'une
/// liste de commandes vide, par exemple) : 0 accueil, 1 catégories,
/// 2 panier, 3 commandes, 4 compte.
final ValueNotifier<int?> ongletAcheteurDemande = ValueNotifier<int?>(null);

/// Position de « Compte » dans la barre du bas.
///
/// Nommée plutôt qu'écrite en clair, comme côté vendeur : un onglet inséré
/// un jour de plus ne doit pas envoyer l'acheteur sur un écran au hasard.
const int ongletAcheteurCompte = 4;

/// Position du « Panier » dans la barre du bas.
///
/// Le panier est au milieu, là où étaient les favoris : il est le geste que
/// l'acheteur répète, et il doit être atteignable depuis n'importe quel
/// onglet. Les favoris, eux, sont passés en tête de l'accueil.
const int ongletAcheteurPanier = 2;

/// Espace acheteur : cinq onglets sous une barre de navigation flottante.
class MainAcheteurPage extends StatefulWidget {
  final User? user;
  final bool isGuest;
  const MainAcheteurPage({super.key, this.user, this.isGuest = false});

  @override
  State<MainAcheteurPage> createState() => _MainAcheteurPageState();
}

class _MainAcheteurPageState extends State<MainAcheteurPage> {
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    ongletAcheteurDemande.addListener(_surOngletDemande);
    // Notifications push des boutiques suivies (cloche) : compte connecté
    // seulement, un invité n'a pas d'abonnements.
    if (!widget.isGuest) {
      WidgetsBinding.instance.addPostFrameCallback((_) => FcmService.init());
    }
  }

  @override
  void dispose() {
    ongletAcheteurDemande.removeListener(_surOngletDemande);
    super.dispose();
  }

  void _surOngletDemande() {
    final i = ongletAcheteurDemande.value;
    if (i == null || !mounted) return;
    ongletAcheteurDemande.value = null;
    setState(() => _selectedIndex = i);
  }

  late final List<Widget> _pages = [
    // Accueil orienté boutiques, personnalisé par le serveur.
    AccueilBoutiquesPage(user: widget.user, isGuest: widget.isGuest),
    const CategoriesPage(),
    // Le panier, en onglet : pas de flèche de retour, et la barre du total
    // décalée pour ne pas passer sous la barre d'onglets.
    const PanierPage(enOnglet: true),
    MesCommandesPage(isGuest: widget.isGuest),
    widget.isGuest ? const GuestProfilPage() : ProfilPage(user: widget.user),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBody: true,
      // Autour de la barre flottante, le fond de l'onglet affiché : blanc
      // pour l'accueil, gris bleuté pour les autres.
      backgroundColor: _selectedIndex == 0
          ? AppColor.kWhite
          : AppColor.kBackground,
      body: OngletsConserves(index: _selectedIndex, pages: _pages),
      bottomNavigationBar: BarreNavigationVerre(
        // Un peu plus bas que chez le vendeur : plus de place pour le contenu.
        margeBas: 4,
        selectedIndex: _selectedIndex,
        onDestinationSelected: (i) => setState(() => _selectedIndex = i),
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: 'Accueil',
          ),
          const NavigationDestination(
            icon: Icon(Icons.storefront_outlined),
            selectedIcon: Icon(Icons.storefront_rounded),
            label: 'Explorer',
          ),
          // Le compte d'articles suivait le panier depuis l'en-tête de
          // l'accueil : il le suit ici. Sans lui, l'acheteur ne saurait plus
          // qu'il a des produits en attente sans ouvrir l'onglet.
          NavigationDestination(
            icon: _IconePanier(
              icone: Icons.shopping_cart_outlined,
              surLequelOnEst: false,
            ),
            selectedIcon: _IconePanier(
              icone: Icons.shopping_cart_rounded,
              surLequelOnEst: true,
            ),
            label: 'Panier',
          ),
          const NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long_rounded),
            label: 'Commandes',
          ),
          const NavigationDestination(
            icon: Icon(Icons.person_outline_rounded),
            selectedIcon: Icon(Icons.person_rounded),
            label: 'Compte',
          ),
        ],
      ),
    );
  }
}

/// L'icône du panier dans la barre du bas, avec le nombre d'articles.
///
/// Le compte est effacé quand l'acheteur EST sur le panier : il a la liste
/// sous les yeux, la pastille ne lui apprendrait rien et viendrait seulement
/// surcharger l'onglet actif.
class _IconePanier extends StatelessWidget {
  final IconData icone;
  final bool surLequelOnEst;

  const _IconePanier({required this.icone, required this.surLequelOnEst});

  @override
  Widget build(BuildContext context) {
    final panier = sl<PanierService>();
    return ListenableBuilder(
      listenable: panier,
      builder: (_, __) {
        final n = panier.nombreArticles;
        return Badge(
          isLabelVisible: n > 0 && !surLequelOnEst,
          backgroundColor: AppColor.kErreur,
          label: Text(n > 99 ? '99+' : '$n'),
          child: Icon(icone),
        );
      },
    );
  }
}

/// Les favoris pour un invité : l'écran qui invite à se connecter.
///
/// Publique parce que l'accueil l'ouvre depuis le cœur de son en-tête, là où
/// se trouvait le panier.
class FavorisInvite extends StatelessWidget {
  const FavorisInvite({super.key});

  @override
  Widget build(BuildContext context) {
    return PageVendeur(
      titre: 'Mes favoris',
      corps: Center(
        child: SingleChildScrollView(
          child: EtatVide(
            icone: Icons.favorite_border_rounded,
            titre: 'Vos boutiques préférées',
            message:
                'Connectez-vous pour suivre des boutiques et recevoir leurs nouveautés et promotions en premier.',
            action: 'Se connecter',
            onAction: () =>
                Navigator.of(context).pushNamed(AppRouter.loginRoute),
          ),
        ),
      ),
    );
  }
}

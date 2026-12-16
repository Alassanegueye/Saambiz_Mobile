// Captures d'écran de l'application avec des données fictives.
//
// Lancer depuis Android Studio (configuration « Aperçu design ») ou :
//   flutter test test_apercu/apercu_test.dart
// Les images arrivent dans test_apercu/captures/, avec journal.txt (requêtes
// sans données prévues, erreurs de mise en page).
//
// Ce dossier est hors de test/ : `flutter test` seul ne le lance pas.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:saambiz/core/widgets/barre_navigation_verre.dart';
import 'package:saambiz/features/auth/domain/entities/user.dart';
import 'package:saambiz/features/auth/presentation/pages/login_page.dart';
import 'package:saambiz/features/catalogue/data/produit_catalogue.dart';
import 'package:saambiz/features/catalogue/presentation/pages/boutique_publique_page.dart';
import 'package:saambiz/features/catalogue/presentation/pages/produit_detail_page.dart';
import 'package:saambiz/features/catalogue/presentation/pages/produits_page.dart';
import 'package:saambiz/features/categories/data/categorie.dart';
import 'package:saambiz/features/categories/data/couleur_produit.dart';
import 'package:saambiz/features/categories/data/specification.dart';
import 'package:saambiz/features/categories/presentation/widgets/champs_specifications.dart';
import 'package:saambiz/features/categories/presentation/widgets/feuille_couleurs.dart';
import 'package:saambiz/features/commande/data/models/commande_model.dart';
import 'package:saambiz/features/commande/presentation/pages/commande_detail_page.dart';
import 'package:saambiz/features/commande/presentation/pages/panier_page.dart';
import 'package:saambiz/features/home/presentation/pages/acheteur/main_client_page.dart';
import 'package:saambiz/features/home/presentation/pages/vendeur/main_vendeur_page.dart';
import 'package:saambiz/features/home/presentation/pages/vendeur/profil_page.dart'
    as vendeur;
import 'package:saambiz/features/catalogue/data/variante_produit.dart';
import 'package:saambiz/features/categories/presentation/widgets/stock_par_variante.dart';
import 'package:saambiz/features/livraison/presentation/pages/frais_livraison_page.dart';
import 'package:saambiz/features/messagerie/presentation/pages/conversations_page.dart';
import 'package:saambiz/features/notifications/presentation/pages/notifications_page.dart';
import 'package:saambiz/features/onboarding/presentation/pages/onboarding_page.dart';
import 'package:saambiz/features/promotions/presentation/pages/promotions_actives_page.dart';
import 'package:saambiz/features/vendeur/presentation/pages/produit_form_page.dart';
import 'package:saambiz/features/signalements/presentation/pages/mes_signalements_page.dart';

import 'donnees.dart';
import 'outils.dart';

const client = User(
  id: 'u-client',
  nom: 'Diop',
  prenom: 'Moussa',
  email: 'moussa.diop@exemple.sn',
  mot_de_passe: '',
  adresse: 'Dakar, Sacré-Cœur 3',
  telephone: '+221781112233',
  role: 'Acheteur',
);

const vendeuse = User(
  id: 'u-vendeur',
  nom: 'Ndiaye',
  prenom: 'Awa',
  email: 'awa.ndiaye@exemple.sn',
  mot_de_passe: '',
  adresse: 'Dakar, Plateau',
  telephone: '+221771234567',
  role: 'Vendeur',
);

/// Ouvre l'onglet [libelle] de la barre de navigation du bas.
Future<void> Function(WidgetTester) onglet(String libelle) => (tester) async {
  await tester.tap(
    find
        .descendant(
          of: find.byType(BarreNavigationVerre),
          matching: find.text(libelle),
        )
        .first,
  );
};

/// Page lue avec des arguments de route (détail de commande).
Widget avecArguments(Widget page, Object arguments) => Navigator(
  onGenerateRoute: (_) => MaterialPageRoute(
    settings: RouteSettings(arguments: arguments),
    builder: (_) => page,
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(preparer);

  // ─── Le choix des couleurs, côté vendeur ────────────────────────────────
  //
  // Capturé au niveau du composant : la feuille s'ouvre par-dessus le
  // formulaire, et une capture de la page entière ne la montrerait pas.
  testWidgets('vendeur champ couleurs', (t) async {
    await capturer(
      t,
      'vendeur_09_champ_couleurs',
      const _ApercuChampCouleurs(),
      hauteur: 420,
      profil: 'vendeur',
    );
  });
  // Le stock par déclinaison, au niveau du composant : dans la page entière
  // il se trouve sous les spécifications, hors de l'écran.
  testWidgets('vendeur stock par declinaison', (t) async {
    await capturer(
      t,
      'vendeur_09c_stock_par_declinaison',
      const _ApercuStockVariante(),
      hauteur: 700,
      profil: 'vendeur',
    );
  });
  testWidgets('vendeur feuille couleurs', (t) async {
    await capturer(
      t,
      'vendeur_09b_feuille_couleurs',
      const Scaffold(
        backgroundColor: Color(0xFFF5F7FB),
        body: Align(
          alignment: Alignment.bottomCenter,
          child: FeuilleCouleurs(
            couleurs: [
              CouleurProduit(code: '#f5f0e1', nom: 'Écru'),
              CouleurProduit(code: '#e67e22', nom: 'Terracotta'),
            ],
          ),
        ),
      ),
      hauteur: 700,
      profil: 'vendeur',
    );
  });

  // ─── Espace client ──────────────────────────────────────────────────────
  testWidgets('client accueil', (t) async {
    await capturer(
      t,
      'client_01_accueil',
      const MainAcheteurPage(user: client),
    );
  });
  testWidgets('client accueil (page entière)', (t) async {
    await capturer(
      t,
      'client_01b_accueil_entier',
      const MainAcheteurPage(user: client),
      hauteur: 2600,
    );
  });
  testWidgets('client categories', (t) async {
    await capturer(
      t,
      'client_02_categories',
      const MainAcheteurPage(user: client),
      action: onglet('Catégories'),
    );
  });
  testWidgets('client favoris', (t) async {
    await capturer(
      t,
      'client_03_favoris',
      const MainAcheteurPage(user: client),
      // Les favoris s'ouvrent désormais par le cœur de l'en-tête, et non
      // plus par un onglet. Visé par son libellé : chercher l'icône attrapait
      // le cœur d'une carte produit, et l'aperçu montrait un produit aimé au
      // lieu de la page des favoris.
      action: (t) async {
        await t.tap(find.byTooltip('Mes favoris'));
      },
    );
  });
  testWidgets('client commandes', (t) async {
    await capturer(
      t,
      'client_04_commandes',
      const MainAcheteurPage(user: client),
      action: onglet('Commandes'),
    );
  });
  testWidgets('client compte', (t) async {
    await capturer(
      t,
      'client_05_compte',
      const MainAcheteurPage(user: client),
      action: onglet('Compte'),
    );
  });
  testWidgets('client signalements', (t) async {
    await capturer(t, 'client_13_signalements', const MesSignalementsPage());
  });
  testWidgets('client promotions', (t) async {
    await capturer(t, 'client_14_promotions', const PromotionsActivesPage());
  });
  testWidgets('client promotions filtres', (t) async {
    await capturer(
      t,
      'client_14b_promotions_filtres',
      const PromotionsActivesPage(),
      action: (t) async {
        await t.tap(find.text('Réduction'));
        await t.pumpAndSettle();
      },
    );
  });
  testWidgets('client notifications', (t) async {
    await capturer(t, 'client_15_notifications', const NotificationsPage());
  });
  testWidgets('client notifications filtres', (t) async {
    await capturer(
      t,
      'client_15b_notifications_filtres',
      const NotificationsPage(),
      action: (t) async {
        await t.tap(find.text('Filtrer'));
        await t.pumpAndSettle();
      },
    );
  });
  testWidgets('client notifications filtrees', (t) async {
    // La rangée des réglages posés, chacun retirable d'une croix.
    await capturer(
      t,
      'client_15c_notifications_filtrees',
      const NotificationsPage(),
      action: (t) async {
        await t.tap(find.text('Non lues'));
        await t.pumpAndSettle();
      },
    );
  });
  testWidgets('client messages', (t) async {
    await capturer(t, 'client_16_messages', const ConversationsPage());
  });
  testWidgets('client messages filtres', (t) async {
    await capturer(
      t,
      'client_16b_messages_filtres',
      const ConversationsPage(),
      action: (t) async {
        await t.tap(find.text('Filtrer'));
        await t.pumpAndSettle();
      },
    );
  });
  testWidgets('client messages filtres poses', (t) async {
    // La rangée des réglages posés, chacun retirable d'une croix.
    await capturer(
      t,
      'client_16c_messages_filtres_poses',
      const ConversationsPage(),
      action: (t) async {
        await t.tap(find.text('Non lues'));
        await t.pumpAndSettle();
      },
    );
  });
  testWidgets('client fiche produit', (t) async {
    await capturer(
      t,
      'client_06_fiche_produit',
      ProduitDetailPage(
        produit: ProduitCatalogue.fromJson(Donnees.produit('p1')),
      ),
    );
  });
  // La fiche après que le client a choisi sa taille et sa couleur : le XL et
  // l'ocre barrés, et ce qu'il reste de la déclinaison retenue. C'est
  // exactement ce qui manquait — le client l'apprenait au paiement.
  testWidgets('client fiche produit — declinaison choisie', (t) async {
    await capturer(
      t,
      'client_06c_fiche_declinaison',
      ProduitDetailPage(
        produit: ProduitCatalogue.fromJson(Donnees.produit('p1')),
      ),
      action: (t) async {
        await t.tap(find.widgetWithText(InkWell, 'M').first);
        await t.pumpAndSettle();
        await t.tap(find.bySemanticsLabel('Ecru'));
        await t.pumpAndSettle();
      },
      hauteur: 1700,
    );
  });

  // Les avis de l'article : la répartition, le badge « achat vérifié », et un
  // avis négatif qui reste publié.
  testWidgets('client avis produit', (t) async {
    await capturer(
      t,
      'client_06d_avis_produit',
      ProduitDetailPage(
        produit: ProduitCatalogue.fromJson(Donnees.produit('p1')),
      ),
      action: (t) async {
        await t.tap(find.textContaining('23 avis'));
        await t.pumpAndSettle();
      },
      hauteur: 900,
    );
  });

  testWidgets('client fiche produit (page entière)', (t) async {
    await capturer(
      t,
      'client_06b_fiche_produit_entiere',
      ProduitDetailPage(
        produit: ProduitCatalogue.fromJson(Donnees.produit('p1')),
      ),
      hauteur: 1700,
    );
  });
  testWidgets('client boutique', (t) async {
    await capturer(
      t,
      'client_07_boutique',
      BoutiquePubliquePage(
        boutiqueId: 'b1',
        apercu: BoutiqueResume.fromJson(Donnees.boutiques.first),
      ),
      hauteur: 1400,
    );
  });
  testWidgets('client categorie', (t) async {
    await capturer(
      t,
      'client_08_resultats_categorie',
      ProduitsPage(
        titre: 'Mode femme',
        categorie: Categorie.fromJson(Donnees.categories.first),
      ),
    );
  });
  testWidgets('client panier', (t) async {
    await capturer(t, 'client_09_panier', const PanierPage());
  });
  testWidgets('client panier (onglet)', (t) async {
    // En onglet, la barre du total doit rester au-dessus de la barre
    // d'onglets, qui flotte par-dessus le contenu.
    await capturer(
      t,
      'client_09b_panier_onglet',
      const MainAcheteurPage(user: client),
      action: onglet('Panier'),
    );
  });
  testWidgets('client detail commande', (t) async {
    await capturer(
      t,
      'client_10_detail_commande',
      avecArguments(
        const CommandeDetailPage(),
        CommandeDetailArgs(
          CommandeModel.fromJson(Donnees.commandesClient.first),
        ),
      ),
      hauteur: 1300,
    );
  });
  testWidgets('connexion', (t) async {
    await capturer(t, 'client_11_connexion', const LoginPage());
  });
  testWidgets('bienvenue', (t) async {
    await capturer(t, 'client_12_bienvenue', const OnboardingPage());
  });

  // ─── Espace vendeur ─────────────────────────────────────────────────────
  testWidgets('vendeur accueil', (t) async {
    await capturer(
      t,
      'vendeur_01_accueil',
      const MainVendeurPage(user: vendeuse),
      profil: 'vendeur',
    );
  });
  testWidgets('vendeur commandes', (t) async {
    await capturer(
      t,
      'vendeur_02_commandes',
      const MainVendeurPage(user: vendeuse),
      action: onglet('Commandes'),
      profil: 'vendeur',
    );
  });
  testWidgets('vendeur boutique', (t) async {
    await capturer(
      t,
      'vendeur_03_boutique',
      const MainVendeurPage(user: vendeuse),
      action: onglet('Boutique'),
      profil: 'vendeur',
    );
  });
  testWidgets('vendeur produits', (t) async {
    await capturer(
      t,
      'vendeur_04_produits',
      const MainVendeurPage(user: vendeuse),
      action: onglet('Produits'),
      profil: 'vendeur',
    );
  });
  testWidgets('vendeur promotions', (t) async {
    await capturer(
      t,
      'vendeur_05_promotions',
      const MainVendeurPage(user: vendeuse),
      action: onglet('Promos'),
      profil: 'vendeur',
    );
  });
  testWidgets('vendeur compte', (t) async {
    await capturer(
      t,
      'vendeur_06_compte',
      const vendeur.ProfilPage(user: vendeuse),
      profil: 'vendeur',
    );
  });
  testWidgets('vendeur detail commande', (t) async {
    await capturer(
      t,
      'vendeur_07_detail_commande',
      avecArguments(
        const CommandeDetailPage(),
        CommandeDetailArgs(
          CommandeModel.fromJson(Donnees.commandesVendeur.first),
          isVendeur: true,
        ),
      ),
      profil: 'vendeur',
      hauteur: 1300,
    );
  });
  testWidgets('vendeur ajout produit', (t) async {
    await capturer(
      t,
      'vendeur_08_ajout_produit',
      const ProduitFormPage(),
      profil: 'vendeur',
    );
  });

  // Les frais de livraison, dans leurs deux états. Ils ne se ressemblent
  // pas : sans tarif, l'écran n'offre que « Ajouter » ; avec, il montre le
  // montant et « Modifier ». Deux captures, pour que la différence se voie.
  testWidgets('vendeur frais de livraison — aucun tarif', (t) async {
    Donnees.fraisLivraison = null;
    addTearDown(() => Donnees.fraisLivraison = 1500);
    await capturer(
      t,
      'vendeur_09_frais_livraison_absents',
      const FraisLivraisonPage(),
      profil: 'vendeur',
    );
  });

  testWidgets('vendeur frais de livraison — tarif enregistré', (t) async {
    Donnees.fraisLivraison = 1500;
    await capturer(
      t,
      'vendeur_10_frais_livraison',
      const FraisLivraisonPage(),
      profil: 'vendeur',
    );
  });
}

/// Le champ « Couleurs » du formulaire produit, avec deux teintes déjà
/// choisies et une couleur héritée de l'ancien champ texte.
class _ApercuChampCouleurs extends StatelessWidget {
  const _ApercuChampCouleurs();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ChampsSpecifications(
          specifications: const [
            SpecificationProduit(
              cle: 'tailles',
              libelle: 'Tailles',
              type: 'variantes',
              libre: true,
            ),
            SpecificationProduit(
              cle: 'couleurs',
              libelle: 'Couleurs',
              type: 'couleurs',
              libre: true,
            ),
          ],
          valeurs: const {
            'tailles': ['S', 'M', 'L'],
            'couleurs': [
              {'code': '#0d1b3d', 'nom': 'Bleu nuit'},
              {'code': '#f2b705', 'nom': 'Ocre'},
              {'nom': 'blanc orange bleu'},
            ],
          },
          erreurs: const {},
          onChanged: (_) {},
        ),
      ),
    );
  }
}

/// Le stock par déclinaison d'une robe en quatre tailles et trois couleurs,
/// suivi par taille seulement — le cas le plus courant chez les vendeurs.
class _ApercuStockVariante extends StatelessWidget {
  const _ApercuStockVariante();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7FB),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: StockParVariante(
          attributs: const {
            'taille': ['S', 'M', 'L', 'XL'],
            'couleurs': [
              {'code': '#0d1b3d', 'nom': 'Bleu nuit'},
              {'code': '#f2b705', 'nom': 'Ocre'},
              {'code': '#f5f0e1', 'nom': 'Ecru'},
            ],
          },
          libelles: const {'taille': 'Taille', 'couleurs': 'Couleurs'},
          initiales: const [
            VarianteProduit(
              id: 'v1',
              combinaison: {'taille': 'S'},
              quantite: 1,
            ),
            VarianteProduit(
              id: 'v2',
              combinaison: {'taille': 'M'},
              quantite: 6,
            ),
            VarianteProduit(
              id: 'v3',
              combinaison: {'taille': 'L'},
              quantite: 3,
            ),
            VarianteProduit(
              id: 'v4',
              combinaison: {'taille': 'XL'},
              quantite: 0,
            ),
          ],
          onChanged: (_) {},
        ),
      ),
    );
  }
}

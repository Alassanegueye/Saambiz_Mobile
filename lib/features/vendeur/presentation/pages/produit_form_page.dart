import 'package:saambiz/core/widgets/page_vendeur.dart';
import 'package:saambiz/core/errors/message_erreur.dart';
import 'package:saambiz/core/widgets/champ_a_completer.dart';
import 'package:saambiz/core/widgets/messages.dart';
import 'package:saambiz/core/widgets/libelle_obligatoire.dart';
import 'package:saambiz/core/widgets/image_produit.dart';
import 'package:saambiz/core/utils/photo_produit.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/constants/devises.dart';
import '../../../../injection_container.dart';
import '../../../home/data/models/produit_model.dart';
import '../../data/datasources/vendeur_produit_datasource.dart';
import '../../data/models/categorie_model.dart';
import '../../../categories/data/specification.dart';
import '../../../categories/presentation/widgets/champs_specifications.dart';
import '../../../categories/presentation/widgets/stock_par_variante.dart';

class _C {
  static const green = Color(0xFF01154B);
  static const black = Color(0xFF01154B);
  static const white = Color(0xFFFFFFFF);
  static const bg = Color(0xFFF4F5F8);
  static const sub = Color(0xFF5B6C8A);
  static const border = Color(0xFFE3E8F0);
}

class ProduitFormPage extends StatefulWidget {
  final ProduitModel? produit; // null = création
  const ProduitFormPage({super.key, this.produit});

  @override
  State<ProduitFormPage> createState() => _ProduitFormPageState();
}

class _ProduitFormPageState extends State<ProduitFormPage> {
  final _formKey = GlobalKey<FormState>();
  final _nomCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  final _prixCtrl = TextEditingController();
  final _qteCtrl = TextEditingController();

  // Repères des champs dans l'écran : ils servent à NOMMER celui qui bloque
  // et à y ramener le vendeur. Le formulaire est plus long qu'un écran, et
  // un message qui dit « complétez » sans dire où oblige à tout relire.
  final _cleNom = GlobalKey<FormFieldState<String>>();
  final _cleDesc = GlobalKey<FormFieldState<String>>();
  final _clePrix = GlobalKey<FormFieldState<String>>();
  final _cleQte = GlobalKey<FormFieldState<String>>();
  final _cleDevises = GlobalKey();
  final _cleCategorie = GlobalKey();
  final _cleSpecs = GlobalKey();

  /// Les champs texte dans l'ordre de l'écran, avec le nom qu'y lit le
  /// vendeur. L'ordre compte : c'est lui qui décide du champ où l'on va.
  late final List<(GlobalKey<FormFieldState<String>>, String)> _champsTexte = [
    (_cleNom, 'Nom du produit'),
    (_cleDesc, 'Description'),
    (_clePrix, 'Prix'),
    (_cleQte, 'Quantité'),
  ];

  final _ds = sl<VendeurProduitDataSource>();
  List<CategorieModel> _categories = [];
  String? _categorieId;
  // Caractéristiques propres à la catégorie (tailles, pointures, parfums…).
  Map<String, dynamic> _attributs = {};
  Map<String, String> _erreursSpecs = {};

  /// Ce qui manque à la catégorie, sous le sélecteur. Le bandeau passe au
  /// bout de quelques secondes ; cette ligne attend que le vendeur choisisse.
  String? _erreurCategorie;

  /// Le stock déclinaison par déclinaison. `null` tant que le vendeur reste en
  /// stock unique : on n'envoie alors rien, et le serveur ne touche à rien.
  List<Map<String, dynamic>>? _variantes;

  /// Les libellés de la catégorie, pour nommer les axes de déclinaison.
  Map<String, String> get _libellesSpecs => {
    for (final s in _specifications) s.cle: s.libelle,
  };

  /// La quantité totale, somme des déclinaisons.
  int get _totalVariantes => (_variantes ?? const []).fold(
    0,
    (somme, v) => somme + ((v['quantite'] as int?) ?? 0),
  );

  /// Le vendeur suit-il son stock déclinaison par déclinaison ?
  bool get _stockDecline => (_variantes ?? const []).isNotEmpty;

  List<SpecificationProduit> get _specifications {
    for (final c in _categories) {
      if (c.id == _categorieId) return c.specifications;
    }
    return const [];
  }

  /// Prix d'affichage dans d'autres devises : la case et ses lignes.
  /// Décochée, l'enregistrement les retire tous.
  bool _autresDevises = false;
  final List<_LigneDevise> _lignesDevises = [];

  String? _imagePath;
  bool _loading = false;
  bool _loadingCats = true;
  String? _erreurCats;

  // Photos supplémentaires. En édition, elles partent tout de suite ; à la
  // création, elles attendent ici et sont envoyées juste après le produit.
  late List<ProduitImage> _imagesExistantes;
  final List<String> _photosEnAttente = [];

  /// Plafond du serveur (upload.array('images', 8)).
  static const int _maxPhotos = 8;
  bool _uploadingImages = false;
  String? _suppressionImageId;

  bool get _isEdit => widget.produit != null;

  @override
  void initState() {
    super.initState();
    final p = widget.produit;
    _imagesExistantes = List<ProduitImage>.from(p?.images ?? const []);
    if (p != null) {
      _nomCtrl.text = p.nom;
      _descCtrl.text = p.description;
      _prixCtrl.text = p.prix;
      _qteCtrl.text = p.quantite.toString();
      _attributs = Map<String, dynamic>.from(p.attributs);
      // Rouvrir une fiche déclinée doit repartir de ses déclinaisons, sinon
      // le premier enregistrement les effacerait toutes.
      if (p.variantes.isNotEmpty) {
        _variantes = [
          for (final v in p.variantes)
            {'combinaison': v.combinaison, 'quantite': v.quantite},
        ];
      }
      if (p.categorieId.isNotEmpty) _categorieId = p.categorieId;
      for (final d in p.prixDevises) {
        _lignesDevises.add(_LigneDevise(code: d.devise, montant: d.prix));
      }
      _autresDevises = _lignesDevises.isNotEmpty;
    }
    _chargerCategories();
  }

  Future<void> _chargerCategories() async {
    setState(() {
      _loadingCats = true;
      _erreurCats = null;
    });
    try {
      final cats = await _ds.categories();
      setState(() {
        _categories = cats;
        _loadingCats = false;
        // Pré-sélection en édition si la catégorie existe
        if (_isEdit && !cats.any((c) => c.id == _categorieId)) {
          final match = cats.where((c) => c.nom == widget.produit!.categorie);
          _categorieId = match.isNotEmpty ? match.first.id : null;
        }
      });
    } catch (e) {
      setState(() {
        _loadingCats = false;
        _erreurCats = e.toString();
      });
    }
  }

  @override
  void dispose() {
    _nomCtrl.dispose();
    _descCtrl.dispose();
    _prixCtrl.dispose();
    _qteCtrl.dispose();
    for (final l in _lignesDevises) {
      l.prix.dispose();
    }
    super.dispose();
  }

  /// Photo principale : source au choix, puis cadrage au carré.
  ///
  /// Une annulation du cadrage laisse la photo précédente en place : mieux
  /// vaut l'ancienne que celle que le vendeur n'a pas validée.
  Future<void> _choisirImage() async {
    final chemin = await choisirPhotoProduit(context);
    if (chemin == null || !mounted) return;
    setState(() => _imagePath = chemin);
  }

  Future<void> _ajouterPhotosSupplementaires() async {
    final reste =
        _maxPhotos - _imagesExistantes.length - _photosEnAttente.length;
    if (reste <= 0) {
      afficherInfo(context, '8 photos supplémentaires au maximum.');
      return;
    }
    final picker = ImagePicker();
    var fichiers = await picker.pickMultiImage(
      imageQuality: 90,
      maxWidth: 1600,
    );
    if (fichiers.isEmpty || !mounted) return;
    if (fichiers.length > reste) fichiers = fichiers.take(reste).toList();

    // Cadrées une par une, au même rapport que la photo principale : une
    // photo secondaire non recadrée réapparaîtrait de travers dans la
    // galerie de la fiche produit. Celles que le vendeur n'a pas validées
    // sont simplement laissées de côté.
    final chemins = <String>[];
    for (final fichier in fichiers) {
      final rognee = await rognerPhotoProduit(fichier.path);
      if (rognee != null) chemins.add(rognee);
    }
    if (chemins.isEmpty || !mounted) return;

    // Nouveau produit : les photos attendent l'enregistrement.
    if (!_isEdit) {
      setState(() => _photosEnAttente.addAll(chemins));
      return;
    }
    setState(() => _uploadingImages = true);
    try {
      await _ds.ajouterImages(widget.produit!.id, chemins);
      if (!mounted) return;
      afficherSucces(context, 'Photos ajoutées');
      // Le produit rafraîchi n'est pas re-fetch ici (pas de usecase dédié
      // dans cet écran) : on affiche un message de succès, la liste sera
      // à jour à la prochaine ouverture / rechargement de "Mes produits".
    } catch (e) {
      if (!mounted) return;
      afficherErreur(
        context,
        messageErreurReseau(
          e,
          repli: 'Les photos n\'ont pas pu être envoyées. Réessayez.',
        ),
      );
    } finally {
      if (mounted) setState(() => _uploadingImages = false);
    }
  }

  Future<void> _supprimerPhoto(ProduitImage image) async {
    if (!_isEdit) return;
    setState(() => _suppressionImageId = image.id);
    try {
      await _ds.supprimerImage(widget.produit!.id, image.id);
      if (!mounted) return;
      setState(() {
        _imagesExistantes.removeWhere((i) => i.id == image.id);
      });
    } catch (e) {
      if (!mounted) return;
      afficherErreur(context, messageErreurReseau(e));
    } finally {
      if (mounted) setState(() => _suppressionImageId = null);
    }
  }

  Future<void> _soumettre() async {
    // Les champs texte d'abord : `validate()` pose les messages rouges sous
    // chacun, et les clés disent LESQUELS, pour les nommer et y revenir.
    if (!_formKey.currentState!.validate()) {
      final defauts = _champsTexte
          .where((c) => c.$1.currentState?.hasError ?? false)
          .toList();
      await signalerChamp(
        context,
        Champ.plusieurs([for (final c in defauts) c.$2]),
        cle: defauts.isEmpty ? null : defauts.first.$1,
      );
      return;
    }
    if (_categorieId == null) {
      setState(() => _erreurCategorie = 'Choisissez la catégorie du produit.');
      await signalerChamp(
        context,
        Champ.choix('Catégorie'),
        cle: _cleCategorie,
        titre: 'Un choix à faire',
      );
      return;
    }
    final erreurDevises = _erreurDevises();
    if (erreurDevises != null) {
      await signalerChamp(context, erreurDevises, cle: _cleDevises);
      return;
    }
    final erreurs = SpecificationProduit.verifier(_specifications, _attributs);
    setState(() => _erreursSpecs = erreurs);
    if (erreurs.isNotEmpty) {
      // Les caractéristiques portent déjà leur erreur, champ par champ : le
      // bandeau les nomme, et l'écran descend jusqu'au bloc.
      await signalerChamp(
        context,
        Champ.plusieurs([
          for (final s in _specifications)
            if (erreurs.containsKey(s.cle)) s.libelle,
        ]),
        cle: _cleSpecs,
      );
      return;
    }
    setState(() => _loading = true);
    try {
      final prix = num.tryParse(_prixCtrl.text.trim()) ?? 0;
      final qte = int.tryParse(_qteCtrl.text.trim()) ?? 0;
      if (_isEdit) {
        await _ds.modifierProduit(
          id: widget.produit!.id,
          nom: _nomCtrl.text.trim(),
          description: _descCtrl.text.trim(),
          prix: prix,
          quantite: qte,
          categorieId: _categorieId,
          imagePath: _imagePath,
          attributs: _attributs,
          prixDevises: _prixDevisesSaisis(),
          variantes: _variantes,
        );
      } else {
        final id = await _ds.ajouterProduit(
          nom: _nomCtrl.text.trim(),
          description: _descCtrl.text.trim(),
          prix: prix,
          quantite: qte,
          categorieId: _categorieId!,
          imagePath: _imagePath,
          attributs: _attributs,
          prixDevises: _prixDevisesSaisis(),
          variantes: _variantes,
        );
        // Les photos supplémentaires suivent le produit. Si leur envoi
        // échoue, le produit reste créé : on le dit, sans tout annuler.
        if (_photosEnAttente.isNotEmpty) {
          try {
            if (id == null) throw Exception('identifiant manquant');
            await _ds.ajouterImages(id, List.of(_photosEnAttente));
          } catch (_) {
            if (mounted) {
              afficherInfo(
                context,
                'Produit créé, mais les photos supplémentaires n\'ont '
                'pas pu être envoyées. Ajoutez-les en modifiant le produit.',
              );
            }
          }
        }
      }
      if (!mounted) return;
      afficherSucces(
        context,
        _isEdit
            ? 'Produit mis à jour avec succès'
            : 'Produit ajouté à votre boutique',
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      afficherErreur(context, messageErreurReseau(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ScaffoldMarine(
      backgroundColor: _C.bg,
      appBar: AppBar(
        title: Text(_isEdit ? 'Modifier le produit' : 'Nouveau produit'),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          // Les champs voisins restent montés : sans eux, le défilement vers
          // un champ à compléter ne trouverait rien (voir montrerChamp).
          cacheExtent: kMargeChampsFormulaire,
          padding: const EdgeInsets.all(16),
          children: [
            _imagePicker(),
            const SizedBox(height: 16),
            _input(
              _nomCtrl,
              'Nom du produit',
              cle: _cleNom,
              // Le clavier propose la majuscule en début de nom ; le serveur
              // la pose de toute façon, mais le vendeur voit tout de suite ce
              // qui sera enregistré.
              casse: TextCapitalization.sentences,
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Nom requis' : null,
            ),
            const SizedBox(height: 12),
            _input(
              _descCtrl,
              'Description',
              maxLines: 3,
              cle: _cleDesc,
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Description requise'
                  : null,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _input(
                    _prixCtrl,
                    'Prix (FCFA)',
                    keyboard: TextInputType.number,
                    cle: _clePrix,
                    validator: (v) => (num.tryParse(v ?? '') == null)
                        ? 'Prix invalide'
                        : null,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  // Quand le stock est décliné, cette case n'est plus saisie
                  // mais CALCULÉE : un seul nombre ne peut pas dire à la fois
                  // « 10 pièces » et « plus de XL ». La laisser modifiable
                  // ferait croire au vendeur qu'il décide, alors que le
                  // serveur la recalcule comme la somme des déclinaisons.
                  child: _input(
                    _qteCtrl,
                    _stockDecline ? 'Quantité (total)' : 'Quantité',
                    keyboard: TextInputType.number,
                    readOnly: _stockDecline,
                    cle: _cleQte,
                    validator: (v) =>
                        (int.tryParse(v ?? '') == null) ? 'Qté invalide' : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            KeyedSubtree(key: _cleDevises, child: _blocDevises()),
            const SizedBox(height: 12),
            KeyedSubtree(key: _cleCategorie, child: _categoriePicker()),
            MessageSousChamp(_erreurCategorie),
            if (_specifications.isNotEmpty) ...[
              const SizedBox(height: 12),
              KeyedSubtree(
                key: _cleSpecs,
                child: ChampsSpecifications(
                  // Nouvelle catégorie = nouveaux champs : la clé force leur
                  // reconstruction (valeurs initiales des champs texte).
                  key: ValueKey(_categorieId),
                  specifications: _specifications,
                  valeurs: _attributs,
                  erreurs: _erreursSpecs,
                  onChanged: (v) => setState(() {
                    _attributs = v;
                    _erreursSpecs.removeWhere((cle, _) => v.containsKey(cle));
                  }),
                ),
              ),
              const SizedBox(height: 12),
              StockParVariante(
                attributs: _attributs,
                libelles: _libellesSpecs,
                initiales: widget.produit?.variantes ?? const [],
                onChanged: (v) => setState(() {
                  _variantes = v;
                  // La case « Quantité » suit la somme, pour que le vendeur
                  // voie tout de suite ce qu'il vient d'annoncer.
                  if (v != null && v.isNotEmpty) {
                    _qteCtrl.text = _totalVariantes.toString();
                  }
                }),
              ),
            ],
            const SizedBox(height: 24),
            _photosSupplementairesSection(),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: _loading ? null : _soumettre,
              style: ElevatedButton.styleFrom(
                backgroundColor: _C.green,
                foregroundColor: _C.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: _loading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      _isEdit ? 'Enregistrer' : 'Publier le produit',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  /// Aperçu de la photo principale, au cadrage exact de la boutique.
  ///
  /// Le bandeau de 170 points de haut montrait une tranche de la photo que le
  /// vendeur ne retrouvait nulle part ailleurs : l'aperçu est maintenant le
  /// carré que verront les clients. Tant qu'il n'y a pas de photo, la zone
  /// reste un simple bouton, sans prendre la hauteur d'un carré vide.
  Widget _imagePicker() {
    final urlExistante = _isEdit ? widget.produit!.image : '';
    final aUnePhoto = _imagePath != null || urlExistante.isNotEmpty;

    return GestureDetector(
      onTap: _choisirImage,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: _C.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _C.border),
        ),
        child: aUnePhoto
            ? ImageProduit(
                urlExistante,
                fichier: _imagePath,
                rayon: BorderRadius.circular(15),
              )
            : const SizedBox(
                height: 170,
                width: double.infinity,
                child: Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.add_a_photo_outlined, color: _C.sub, size: 32),
                      SizedBox(height: 8),
                      Text(
                        'Ajouter une photo',
                        style: TextStyle(color: _C.sub),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _photosSupplementairesSection() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _C.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _C.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Photos supplémentaires',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: _C.black,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: _uploadingImages
                    ? null
                    : _ajouterPhotosSupplementaires,
                icon: _uploadingImages
                    ? const SizedBox(
                        height: 16,
                        width: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.add_photo_alternate_outlined, size: 18),
                label: const Text('Ajouter'),
                style: TextButton.styleFrom(foregroundColor: _C.green),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_photosEnAttente.isNotEmpty) ...[
            SizedBox(
              height: 90,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _photosEnAttente.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, i) => Stack(
                  clipBehavior: Clip.none,
                  children: [
                    ImageProduit(null, fichier: _photosEnAttente[i], cote: 90),
                    Positioned(
                      top: -6,
                      right: -6,
                      child: GestureDetector(
                        onTap: () =>
                            setState(() => _photosEnAttente.removeAt(i)),
                        child: const CircleAvatar(
                          radius: 12,
                          backgroundColor: Colors.red,
                          child: Icon(
                            Icons.close,
                            size: 14,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          if (_imagesExistantes.isEmpty && _photosEnAttente.isEmpty)
            Text(
              _isEdit
                  ? 'Aucune photo supplémentaire pour ce produit.'
                  : 'Ajoutez d\'autres photos du produit si vous le souhaitez '
                        '(8 au maximum).',
              style: const TextStyle(color: _C.sub, fontSize: 13),
            )
          else if (_imagesExistantes.isNotEmpty)
            SizedBox(
              height: 90,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _imagesExistantes.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, i) {
                  final img = _imagesExistantes[i];
                  final suppression = _suppressionImageId == img.id;
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      ImageProduit(img.url, cote: 90, largeurServeur: 240),
                      Positioned(
                        top: -6,
                        right: -6,
                        child: GestureDetector(
                          onTap: suppression
                              ? null
                              : () => _supprimerPhoto(img),
                          child: CircleAvatar(
                            radius: 12,
                            backgroundColor: Colors.red,
                            child: suppression
                                ? const SizedBox(
                                    height: 12,
                                    width: 12,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 1.5,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(
                                    Icons.close,
                                    size: 14,
                                    color: Colors.white,
                                  ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
        ],
      ),
    );
  }

  Widget _categoriePicker() {
    if (_loadingCats) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: LinearProgressIndicator(),
      );
    }
    // Une liste vide désactive le menu sans rien dire : on l'explique.
    if (_erreurCats != null || _categories.isEmpty) {
      return Row(
        children: [
          const Expanded(child: Text('Catégories indisponibles')),
          TextButton(
            onPressed: _chargerCategories,
            child: const Text('Réessayer'),
          ),
        ],
      );
    }
    return DropdownButtonFormField<String>(
      initialValue: _categorieId,
      isExpanded: true,
      decoration: _decoration('Catégorie'),
      items: _categories
          .map((c) => DropdownMenuItem(value: c.id, child: Text(c.nom)))
          .toList(),
      // Des pointures n'ont pas de sens pour un jus : changer de catégorie
      // repart de caractéristiques vides.
      onChanged: (v) => setState(() {
        if (v != _categorieId) {
          _attributs = {};
          _erreursSpecs = {};
        }
        _categorieId = v;
        _erreurCategorie = null;
      }),
    );
  }

  // ── Prix dans d'autres devises ────────────────────────────────────────
  //
  // Pour le client de la diaspora qui lit un prix en francs sans savoir ce
  // qu'il vaut chez lui. Chaque montant est saisi à la main : une conversion
  // automatique ferait bouger les prix du vendeur tout seuls, au gré d'un
  // taux de change. Et le paiement reste en francs, toujours.

  void _basculerDevises() {
    setState(() {
      _autresDevises = !_autresDevises;
      // Cocher la case sans rien proposer laisserait l'écran muet : la
      // première ligne s'ouvre d'elle-même.
      if (_autresDevises && _lignesDevises.isEmpty) _ajouterLigneDevise();
    });
  }

  void _ajouterLigneDevise() {
    final libres = kDevises.keys.where(
      (c) => !_lignesDevises.any((l) => l.code == c),
    );
    _lignesDevises.add(
      _LigneDevise(code: libres.isEmpty ? null : libres.first),
    );
  }

  void _retirerLigneDevise(int i) {
    setState(() {
      _lignesDevises.removeAt(i).prix.dispose();
      // Plus une seule ligne : la case se décoche, sinon elle promettrait un
      // bloc vide.
      if (_lignesDevises.isEmpty) _autresDevises = false;
    });
  }

  /// Ce qui part au serveur. Toujours une liste, jamais `null` : une liste
  /// vide est la façon de retirer les prix en devises d'un produit.
  List<PrixDevise> _prixDevisesSaisis() {
    if (!_autresDevises) return const [];
    return [
      for (final l in _lignesDevises)
        if (l.code != null)
          PrixDevise(
            devise: l.code!,
            prix: l.valeur ?? 0,
            symbole: kDevises[l.code!]?.symbole ?? l.code!,
          ),
    ];
  }

  /// Ce qui manque pour enregistrer, dit au vendeur avant l'envoi.
  ///
  /// Le champ en cause ouvre la phrase, comme partout ailleurs : la devise
  /// quand elle est connue, « Autres devises » tant qu'elle ne l'est pas.
  String? _erreurDevises() {
    if (!_autresDevises) return null;
    final vues = <String>{};
    for (final l in _lignesDevises) {
      if (l.code == null) {
        return 'Autres devises : choisissez la devise de chaque prix.';
      }
      if (!vues.add(l.code!)) {
        return Champ.invalide(l.code!, 'un seul prix par devise');
      }
      final valeur = l.valeur;
      if (valeur == null || valeur <= 0) {
        return Champ.invalide(l.code!, 'saisissez le prix');
      }
    }
    return null;
  }

  Widget _blocDevises() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: _basculerDevises,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                SizedBox(
                  width: 22,
                  height: 22,
                  child: Checkbox(
                    value: _autresDevises,
                    onChanged: (_) => _basculerDevises(),
                    activeColor: _C.green,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                  ),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text(
                    'Afficher aussi le prix dans d\'autres devises',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: _C.black,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_autresDevises) ...[
          const Padding(
            padding: EdgeInsets.only(left: 34, bottom: 12),
            child: Text(
              'Pour vos clients à l\'étranger. Le paiement se fait toujours '
              'en francs CFA.',
              style: TextStyle(fontSize: 12.5, height: 1.4, color: _C.sub),
            ),
          ),
          for (var i = 0; i < _lignesDevises.length; i++) ...[
            _ligneDevise(i),
            const SizedBox(height: 10),
          ],
          if (_lignesDevises.length < kMaxPrixDevises)
            TextButton.icon(
              onPressed: () => setState(_ajouterLigneDevise),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Ajouter une devise'),
              style: TextButton.styleFrom(
                foregroundColor: _C.green,
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
            )
          else
            const Text(
              '$kMaxPrixDevises devises au plus.',
              style: TextStyle(fontSize: 12.5, color: _C.sub),
            ),
        ],
      ],
    );
  }

  Widget _ligneDevise(int i) {
    final ligne = _lignesDevises[i];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 118,
          child: DropdownButtonFormField<String>(
            initialValue: ligne.code,
            isExpanded: true,
            decoration: _decoration('Devise'),
            items: [
              for (final d in kDevises.values)
                DropdownMenuItem(
                  value: d.code,
                  // Une devise déjà prise reste visible mais inerte : plus
                  // clair qu'une liste qui rétrécit à chaque ajout.
                  enabled:
                      d.code == ligne.code ||
                      !_lignesDevises.any((l) => l.code == d.code),
                  child: Text(d.code, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (v) => setState(() => ligne.code = v),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: TextFormField(
            controller: ligne.prix,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: _decoration(
              ligne.code == null
                  ? 'Prix'
                  : 'Prix en ${kDevises[ligne.code]?.symbole ?? ligne.code}',
            ),
            validator: (v) {
              if (!_autresDevises) return null;
              final montant = _LigneDevise.lire(v);
              return (montant == null || montant <= 0) ? 'Prix invalide' : null;
            },
            onChanged: (_) => setState(() {}),
          ),
        ),
        IconButton(
          onPressed: () => _retirerLigneDevise(i),
          icon: const Icon(Icons.close_rounded, size: 20),
          color: _C.sub,
          tooltip: 'Retirer cette devise',
        ),
      ],
    );
  }

  InputDecoration _decoration(String hint) => InputDecoration(
    label: LibelleObligatoire(hint),
    filled: true,
    fillColor: _C.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _C.border),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _C.green),
    ),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: _C.border),
    ),
  );

  Widget _input(
    TextEditingController c,
    String hint, {
    TextInputType? keyboard,
    int maxLines = 1,
    bool readOnly = false,
    String? Function(String?)? validator,
    GlobalKey<FormFieldState<String>>? cle,
    TextCapitalization casse = TextCapitalization.none,
  }) {
    return TextFormField(
      key: cle,
      controller: c,
      keyboardType: keyboard,
      maxLines: maxLines,
      readOnly: readOnly,
      validator: validator,
      textCapitalization: casse,
      decoration: _decoration(hint),
    );
  }
}

/// Une ligne « devise + prix » du formulaire produit.
///
/// Le code peut être nul le temps que le vendeur choisisse ; le montant vit
/// dans un contrôleur, comme les autres champs de l'écran.
class _LigneDevise {
  String? code;
  final TextEditingController prix;

  _LigneDevise({this.code, double? montant})
    : prix = TextEditingController(text: _texte(montant));

  /// Le montant saisi, ou `null` s'il n'est pas lisible.
  double? get valeur => lire(prix.text);

  /// La virgule est ce que tape un clavier français : elle vaut un point.
  static double? lire(String? texte) =>
      double.tryParse((texte ?? '').trim().replaceAll(',', '.'));

  /// « 12.5 », mais « 12 » et non « 12.0 » : un prix rond ne gagne rien à
  /// traîner une décimale.
  static String _texte(double? montant) {
    if (montant == null || montant <= 0) return '';
    return montant == montant.roundToDouble()
        ? montant.toStringAsFixed(0)
        : montant.toString();
  }
}

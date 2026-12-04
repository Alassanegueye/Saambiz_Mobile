package com.saambiz.app

import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/// Activité hôte de l'application, plus le pont qui permet au Dart de
/// protéger un écran contre les captures.
///
/// `FLAG_SECURE` est un drapeau de FENÊTRE : il interdit la capture d'écran
/// ET la vignette que le système garde pour le sélecteur d'applications.
/// Il se pose à l'entrée d'un écran sensible et se retire à la sortie — le
/// poser une fois pour toute l'application bloquerait les captures partout,
/// y compris sur le catalogue et le panier, où elles sont légitimes (un
/// client qui envoie une fiche produit à un proche).
///
/// Un seul écran le justifie aujourd'hui : la certification vendeur, qui
/// affiche le recto et le verso d'une pièce d'identité. Le Dart appelle
/// `activer` à son `initState` et `desactiver` à son `dispose`.
class MainActivity : FlutterActivity() {
    private companion object {
        /// Le même nom côté iOS, voir ios/Runner/AppDelegate.swift.
        const val CANAL = "saambiz/protection_ecran"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CANAL)
            .setMethodCallHandler { appel, reponse ->
                // Le gestionnaire est appelé sur le fil principal, celui de
                // l'interface : `window` s'y manipule sans précaution.
                when (appel.method) {
                    "activer" -> {
                        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        reponse.success(true)
                    }
                    "desactiver" -> {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        reponse.success(true)
                    }
                    // Un nom inconnu doit remonter en erreur côté Dart, pas
                    // passer pour un succès : sinon un appel mal orthographié
                    // laisserait l'écran sans protection, en silence.
                    else -> reponse.notImplemented()
                }
            }
    }
}

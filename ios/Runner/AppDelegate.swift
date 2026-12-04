import Flutter
import UIKit
import UserNotifications
import FirebaseCore

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  /// Le même nom de canal côté Android, voir MainActivity.kt.
  private static let canalProtectionEcran = "saambiz/protection_ecran"

  /// Retenu volontairement : un `FlutterMethodChannel` non référencé est
  /// libéré et cesse silencieusement de recevoir les appels.
  private var canalProtection: FlutterMethodChannel?

  /// Vrai tant qu'un écran sensible est affiché. Seule la certification
  /// vendeur l'active, parce qu'elle montre le recto et le verso d'une pièce
  /// d'identité ; masquer en permanence priverait l'utilisateur de la
  /// vignette du sélecteur d'applications sur tout le reste.
  private var protectionDemandee = false

  /// La vue opaque posée sur la fenêtre le temps de la capture système.
  private var masque: UIView?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Notifications push : Firebase ne démarre que si GoogleService-Info.plist
    // est dans l'application (console Firebase → app iOS « com.saambiz.app »).
    // Sans ce garde, FirebaseApp.configure() plante l'application au lancement.
    if Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil {
      FirebaseApp.configure()
    } else {
      NSLog("GoogleService-Info.plist introuvable : notifications push désactivées sur iOS.")
    }
    UNUserNotificationCenter.current().delegate = self
    observerLesPassagesEnArrierePlan()
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    brancherLaProtectionEcran(engineBridge.applicationRegistrar.messenger())
  }

  // MARK: - Protection contre la capture système
  //
  // Quand l'application passe en arrière-plan, iOS photographie l'écran pour
  // la vignette du sélecteur d'applications et range l'image EN CLAIR dans le
  // conteneur de l'application (Library/Caches/Snapshots). Sur l'écran de
  // certification, cette image est une photo de pièce d'identité.
  //
  // iOS n'a pas d'équivalent de `FLAG_SECURE` : la seule parade est de
  // recouvrir la fenêtre juste avant que le système ne prenne la photo. À
  // dire franchement, la protection est donc plus faible que sur Android —
  // elle couvre la vignette rangée sur le disque, PAS la capture d'écran que
  // l'utilisateur déclenche lui-même, qu'iOS ne permet pas d'empêcher.

  private func brancherLaProtectionEcran(_ messager: FlutterBinaryMessenger) {
    let canal = FlutterMethodChannel(
      name: AppDelegate.canalProtectionEcran,
      binaryMessenger: messager
    )
    canal.setMethodCallHandler { [weak self] appel, reponse in
      switch appel.method {
      case "activer":
        self?.protectionDemandee = true
        reponse(true)
      case "desactiver":
        self?.protectionDemandee = false
        self?.demasquer()
        reponse(true)
      // Un nom inconnu doit remonter en erreur côté Dart, pas passer pour un
      // succès : sinon un appel mal orthographié laisserait l'écran sans
      // protection, en silence.
      default:
        reponse(FlutterMethodNotImplemented)
      }
    }
    canalProtection = canal
  }

  private func observerLesPassagesEnArrierePlan() {
    // Cette application déclare une scène (`FlutterSceneDelegate` dans
    // Info.plist, clé UIApplicationSceneManifest). UIKit remet alors le cycle
    // de vie au délégué de SCÈNE et n'appelle PLUS
    // `applicationWillResignActive` sur ce délégué-ci : y poser le masque ne
    // ferait rien du tout. D'où l'écoute par notifications, qui couvre les
    // deux cycles de vie — celui des scènes aujourd'hui, celui de
    // l'application si le manifeste de scènes disparaissait un jour.
    let centre = NotificationCenter.default
    centre.addObserver(
      self, selector: #selector(masquer),
      name: UIScene.willDeactivateNotification, object: nil)
    centre.addObserver(
      self, selector: #selector(demasquer),
      name: UIScene.didActivateNotification, object: nil)
    centre.addObserver(
      self, selector: #selector(masquer),
      name: UIApplication.willResignActiveNotification, object: nil)
    centre.addObserver(
      self, selector: #selector(demasquer),
      name: UIApplication.didBecomeActiveNotification, object: nil)
  }

  @objc private func masquer() {
    // Les deux notifications arrivent toutes les deux : le garde sur `masque`
    // évite d'empiler deux vues.
    guard protectionDemandee, masque == nil, let fenetre = fenetreAffichee() else { return }
    let vue = UIView(frame: fenetre.bounds)
    vue.backgroundColor = .systemBackground
    vue.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    vue.isUserInteractionEnabled = false
    fenetre.addSubview(vue)
    masque = vue
  }

  @objc private func demasquer() {
    masque?.removeFromSuperview()
    masque = nil
  }

  private func fenetreAffichee() -> UIWindow? {
    // C'est la fenêtre de la scène qui est photographiée ; `self.window` est
    // nil dans une application à scènes, et ne sert que de repli.
    let fenetreDeScene = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
      .first { $0.isKeyWindow }
    return fenetreDeScene ?? window
  }
}

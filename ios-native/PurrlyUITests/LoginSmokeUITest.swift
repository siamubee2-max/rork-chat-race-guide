import XCTest

/// Régression du refus App Review 2.1(a) du 4 déc. 2026 :
/// « unable to access the app because the app prompted an error when we
/// attempted to login ».
///
/// Cause : un build archivé avec les placeholders de `Secrets.xcconfig`
/// (`SUPABASE_URL=your-project`) → toute connexion échouait.
///
/// Ce test lance l'app **sans** `-uiTesting` (donc avec la vraie configuration
/// et le vrai réseau), saisit les identifiants du compte de démonstration
/// fourni à Apple et vérifie qu'aucune erreur n'apparaît et que la barre
/// d'onglets (donc la session authentifiée) s'affiche.
///
/// ⚠️ Nécessite le réseau et un backend joignable ; il n'est donc pas exécuté
/// par la commande de test par défaut (`-skip-testing:PurrlyUITests`).
@MainActor
final class LoginSmokeUITest: XCTestCase {

    private var app: XCUIApplication!

    /// Compte de démonstration transmis à l'App Review. Surchargeable par
    /// variables d'environnement pour ne rien figer dans le code de test.
    private var demoEmail: String {
        ProcessInfo.processInfo.environment["PURRLY_DEMO_EMAIL"] ?? "review@purrly.app"
    }

    private var demoPassword: String {
        ProcessInfo.processInfo.environment["PURRLY_DEMO_PASSWORD"] ?? "AppReview2026!"
    }

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        app = XCUIApplication()
        // Volontairement AUCUN `-uiTesting` : on veut le vrai chemin réseau.
        // `-resetAuth` (DEBUG) garantit un départ déconnecté même si une
        // session d'un run précédent traîne dans le Keychain du simulateur.
        app.launchArguments += ["-resetAuth"]
        app.launch()
    }

    func testLiveLoginWithDemoAccountReachesMainApp() {
        // 1. Écran de sélection de langue (premier lancement sur simulateur neuf).
        let englishButton = app.buttons["English"]
        if englishButton.waitForExistence(timeout: 10) {
            englishButton.tap()
        }

        // 2. Écran de connexion : les deux champs doivent être présents.
        let emailField = app.textFields.firstMatch
        XCTAssertTrue(emailField.waitForExistence(timeout: 15),
                      "L'écran de connexion doit proposer un champ e-mail")

        // 3. Aucune erreur ne doit s'afficher avant même d'avoir tenté.
        XCTAssertTrue(app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Erreur : ")).allElementsBoundByIndex.isEmpty,
                      "Aucune erreur ne doit apparaître à l'ouverture de l'écran de connexion")

        // 4. Saisie des identifiants, comme le ferait l'App Review.
        emailField.tap()
        emailField.typeText(demoEmail)

        let secure = app.secureTextFields.firstMatch
        XCTAssertTrue(secure.waitForExistence(timeout: 5), "Champ mot de passe attendu")
        secure.tap()
        secure.typeText(demoPassword)

        let signIn = app.buttons["Se connecter"].firstMatch
        XCTAssertTrue(signIn.waitForExistence(timeout: 5), "Bouton de connexion attendu")
        signIn.tap()

        // 5. La barre d'onglets n'apparaît qu'une fois authentifié.
        let tabBar = app.tabBars.firstMatch
        XCTAssertTrue(tabBar.waitForExistence(timeout: 40),
                      "La connexion doit réussir et mener à l'app principale (5 onglets)")

        // 6. Aucune erreur de connexion ne doit rester affichée.
        let errors = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Erreur : ")).allElementsBoundByIndex.map(\.label)
        XCTAssertTrue(errors.isEmpty, "Aucune erreur de connexion attendue, vu : \(errors)")
    }
}

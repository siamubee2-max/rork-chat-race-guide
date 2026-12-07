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
        ProcessInfo.processInfo.environment["PURRLY_DEMO_EMAIL"] ?? "demo@inferencevision.store"
    }

    /// Jamais de mot de passe dans le dépôt : fourni uniquement par
    /// `PURRLY_DEMO_PASSWORD`. Sans lui, le test est ignoré (XCTSkip).
    private var demoPassword: String? {
        ProcessInfo.processInfo.environment["PURRLY_DEMO_PASSWORD"]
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

    func testLiveLoginWithDemoAccountReachesMainApp() throws {
        guard let password = demoPassword, !password.isEmpty else {
            throw XCTSkip("PURRLY_DEMO_PASSWORD non défini : test de connexion live ignoré")
        }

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
        secure.typeText(password)

        // Identifiant stable : après le choix de la langue l'interface bascule
        // dans la langue choisie, donc le libellé du bouton change.
        let signIn = app.buttons["auth.login.button"].firstMatch
        XCTAssertTrue(signIn.waitForExistence(timeout: 5), "Bouton de connexion attendu")
        signIn.tap()

        // 5. Après connexion, iOS peut proposer d'enregistrer le mot de passe et
        //    l'app affiche les règles de la communauté (UGC) par-dessus l'app
        //    principale : on traverse ces deux écrans comme le ferait un testeur.
        let laterButton = app.buttons["Plus tard"]
        if laterButton.waitForExistence(timeout: 6) { laterButton.tap() }

        let acceptRules = app.buttons["moderation.acceptTerms"]
        if acceptRules.waitForExistence(timeout: 8) { acceptRules.tap() }

        // 6. L'app principale n'apparaît qu'une fois authentifié. On vise
        //    `mainTabView` et non `tabBars` : sur iPad, SwiftUI rend la barre
        //    d'onglets en haut de l'écran et XCUITest ne l'expose pas comme
        //    `TabBar` (le test doit passer sur iPhone comme sur iPad).
        let mainApp = app.otherElements["mainTabView"].firstMatch
        XCTAssertTrue(mainApp.waitForExistence(timeout: 40),
                      "La connexion doit réussir et mener à l'app principale")

        // 6. Aucune erreur de connexion ne doit rester affichée.
        let errors = app.staticTexts.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Erreur : ")).allElementsBoundByIndex.map(\.label)
        XCTAssertTrue(errors.isEmpty, "Aucune erreur de connexion attendue, vu : \(errors)")
    }
}

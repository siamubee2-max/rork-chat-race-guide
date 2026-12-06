import Foundation
import Observation
import WidgetKit

@Observable
@MainActor
final class AppEnvironment {
    let auth = AuthService()
    let breeds = BreedCatalog()
    let cats = CatPersistence()
    let community = CommunityStore()
    let moderation = ModerationStore()
    /// Pile IA avec comptage centralisé (M7) : chaque envoi réussi, quel que
    /// soit l'écran, consomme un message du quota UI.
    var aiChat: AISending { CountingAISender(inner: AIChatService(), counter: limits) }
    let limits = UsageLimits()
    let emergency = EmergencyStore()
    let discussions = DiscussionsStore()
    let expenses = ExpenseStore()
    let gamification = GamificationStore()
    let reminders = ReminderStore()
    let shopping = ShoppingStore()
    let subscriptions = SubscriptionService()
    let breedClassifier = BreedClassifierService()

    var hasSelectedLanguage: Bool = UserDefaults.standard.bool(forKey: "language_selected") {
        didSet { UserDefaults.standard.set(hasSelectedLanguage, forKey: "language_selected") }
    }

    func bootstrap() async {
        breeds.loadIfNeeded()
        cats.load()
        community.loadIfNeeded()

        // Toute mise à jour d'entitlement RevenueCat (achat, expiration,
        // renouvellement, autre appareil) réaligne le flag UI `limits.isPremium`.
        subscriptions.onEntitlementChange = { [weak self] _ in
            self?.syncEntitlements()
        }

        // Mode tests UI : état connecté déterministe, pas d'auth réseau,
        // store de chats vide pour que chaque run reparte propre.
        // RevenueCat ne démarre pas (pas de clé en test) → mode dégradé.
        // DEBUG uniquement (red-team M5) : en Release, `-uiTesting` est ignoré.
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-uiTesting") {
            hasSelectedLanguage = true
            cats.save([])
            UserDefaults.standard.removeObject(forKey: "assistant_chat_history")
            auth.enterUITestMode()
            // Bypass la porte de règles communautaires (sinon le fullScreenCover
            // bloque l'accès à l'app sur un simulateur neuf pendant les captures).
            moderation.acceptTerms()
            syncEntitlements()
            updateWidgetSnapshot()
            return
        }
        #endif

        // Configure RevenueCat en anonyme dès le lancement.
        subscriptions.start()

        // DEBUG uniquement : permet au test de connexion de repartir d'un état
        // déconnecté (sinon une session Keychain d'un run précédent masque
        // l'écran de connexion). Ignoré en Release.
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-resetAuth") {
            await auth.signOut()
        }
        #endif

        await auth.bootstrap()

        // Lie l'achat à l'id Supabase (identité partagée avec Expo + webhook).
        if let userID = auth.currentUser?.id {
            await subscriptions.identify(userID: userID)
        }

        // Renvoie les signalements restés en file d'attente (échec réseau antérieur).
        await moderation.flushPendingReports()

        syncEntitlements()
        updateWidgetSnapshot()
    }

    /// Aligne le flag UI `limits.isPremium` sur l'accès payant.
    /// Premium si le palier serveur l'indique OU si l'entitlement RevenueCat est actif
    /// (déverrouillage immédiat après achat, avant que le webhook ne mette à jour Supabase).
    /// À appeler après bootstrap et après une connexion/inscription.
    func syncEntitlements() {
        // M6 : respecte l'expiration (miroir du gate serveur), pas seulement le palier.
        let serverPremium = auth.currentUser?.isPremiumActive ?? false
        limits.isPremium = serverPremium || subscriptions.isPremium
    }

    /// À appeler après une connexion/inscription réussie : lie l'achat RevenueCat
    /// à l'id Supabase puis réaligne l'accès payant.
    func refreshSubscriberIdentity() async {
        if let userID = auth.currentUser?.id {
            await subscriptions.identify(userID: userID)
        }
        syncEntitlements()
        // Une session vient d'exister : les signalements en attente peuvent partir.
        await moderation.flushPendingReports()
    }

    /// À appeler après déconnexion : repasse RevenueCat en anonyme puis réaligne.
    func signOutSubscriber() async {
        await subscriptions.signOut()
        syncEntitlements()
    }

    /// Écrit l'instantané partagé lu par le widget d'accueil et recharge ses timelines.
    func updateWidgetSnapshot() {
        let upcoming = reminders.reminders
            .filter { !$0.isCompleted && $0.date >= Date() }
            .min { $0.date < $1.date }

        let snapshot = PurrlyWidgetSnapshot(
            headline: cats.cats.first?.name ?? "Purrly",
            subtitle: breeds.breeds.isEmpty
                ? "Identifiez la race de votre chat"
                : "\(breeds.breeds.count) races · scan IA",
            breedCount: breeds.breeds.count,
            nextReminderTitle: upcoming?.title,
            nextReminderDate: upcoming?.date
        )
        PurrlyWidgetStore.save(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
    }
}

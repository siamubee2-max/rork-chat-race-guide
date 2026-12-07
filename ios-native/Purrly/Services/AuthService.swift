import Foundation
import Supabase

@Observable
@MainActor
final class AuthService{
    private(set) var currentUser: UserProfile?
    private(set) var isLoading = true
    var lastError: String?

    private var client: SupabaseClient?

    init() {
        if AppConfiguration.isSupabaseConfigured,
           let url = AppConfiguration.supabaseURL,
           let key = AppConfiguration.supabaseAnonKey {
            client = SupabaseClient(supabaseURL: url, supabaseKey: key)
        }
    }

    var isAuthenticated: Bool { currentUser != nil }

    /// Choisit le jeton à envoyer aux Edge Functions : celui du SDK (rafraîchi
    /// automatiquement) s'il est disponible, sinon la copie Keychain.
    static func resolveToken(sdkToken: String?, keychainToken: String?) -> String? {
        for candidate in [sdkToken, keychainToken] {
            if let token = candidate, !token.isEmpty { return token }
        }
        return nil
    }

    /// Jeton d'accès **valide** pour les appels réseau (Edge Functions, `verify_jwt`).
    ///
    /// Le JWT Supabase expire (~1 h). Ne jamais lire `KeychainStore.read(.accessToken)`
    /// directement : cette copie est écrite au `signIn` et n'était jamais rafraîchie,
    /// donc scan / chat / Photo Booth / suppression de compte renvoyaient 401 après
    /// expiration. `client.auth.session` rafraîchit la session si nécessaire ; on
    /// réaligne alors la copie Keychain. Repli sur le Keychain si le SDK n'a pas de
    /// session (hors-ligne, mode démo, tests UI).
    func validAccessToken() async -> String? {
        var sdkToken: String?
        if let client, let session = try? await client.auth.session {
            sdkToken = session.accessToken
            if KeychainStore.read(.accessToken) != session.accessToken {
                try? KeychainStore.save(session.accessToken, for: .accessToken)
            }
        }
        return Self.resolveToken(sdkToken: sdkToken, keychainToken: KeychainStore.read(.accessToken))
    }

    /// Hook réservé aux tests UI (lancé via l'argument `-uiTesting`).
    /// Place l'app dans un état connecté déterministe, sans réseau.
    /// **DEBUG uniquement** (red-team M5) : en Release, `-uiTesting` ne fait rien,
    /// sinon n'importe quel lancement avec cet argument obtiendrait le palier pro.
    func enterUITestMode() {
        #if DEBUG
        // Token factice : les services réseau exigent un accessToken non vide
        // (le stub StubURLProtocol répond sans le valider).
        try? KeychainStore.save("uitest-token", for: .accessToken)
        currentUser = UserProfile(
            id: "uitest-user",
            email: "uitest@inferencevision.store",
            name: "UITest",
            subscriptionTier: .pro,
            // Fixture : expiration lointaine — la règle serveur (et donc
            // isPremiumActive) exige une date valide (red-team M6).
            subscriptionExpiry: .distantFuture
        )
        isLoading = false
        #endif
    }

    func bootstrap() async {
        defer { isLoading = false }
        guard let client else {
            // Mode démo hors-ligne si Supabase non configuré.
            // DEBUG uniquement (red-team M5) : en Release, une config manquante
            // ne doit pas accorder le premium à n'importe quel identifiant.
            #if DEBUG
            if let email = KeychainStore.read(.accessToken), !email.isEmpty {
                currentUser = UserProfile(
                    id: "local-demo",
                    email: email,
                    name: "Utilisateur",
                    subscriptionTier: .premium,
                    subscriptionExpiry: .distantFuture
                )
            }
            #endif
            return
        }

        do {
            let session = try await client.auth.session
            // Réaligne la copie Keychain sur la session (éventuellement rafraîchie).
            try? KeychainStore.save(session.accessToken, for: .accessToken)
            await loadProfile(userId: session.user.id, email: session.user.email ?? "")
        } catch {
            // Ne PAS détruire la session sur une erreur réseau transitoire :
            // un simple hoquet déconnecterait un utilisateur parfaitement valide.
            // On n'efface le keychain que pour une vraie erreur d'auth.
            if error is URLError {
                lastError = "Connexion impossible — réessayez."
                // currentUser reste nil pour cette session, mais les tokens sont
                // préservés : un relancement réseau OK ré-authentifiera.
            } else {
                KeychainStore.clearSession()
                currentUser = nil
            }
        }
    }

    func signIn(email: String, password: String) async -> Bool {
        lastError = nil
        let normalized = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        guard let client else {
            // Auth locale de secours pour développement. DEBUG uniquement
            // (red-team M5) : en Release, sans Supabase, la connexion échoue
            // au lieu d'octroyer le premium à n'importe quelles crédentielles.
            #if DEBUG
            try? KeychainStore.save(normalized, for: .accessToken)
            currentUser = UserProfile(
                id: "local-\(normalized)",
                email: normalized,
                name: normalized.components(separatedBy: "@").first ?? "Utilisateur",
                subscriptionTier: .premium,   // démo hors-ligne uniquement (Supabase non configuré)
                subscriptionExpiry: .distantFuture
            )
            return true
            #else
            lastError = "Service indisponible."
            return false
            #endif
        }

        do {
            let session = try await client.auth.signIn(email: normalized, password: password)
            try KeychainStore.save(session.accessToken, for: .accessToken)
            await loadProfile(userId: session.user.id, email: normalized)
            return currentUser != nil
        } catch {
            lastError = error.localizedDescription
            return false
        }
    }

    func signUp(email: String, password: String, name: String) async -> Bool {
        lastError = nil
        let normalized = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let client else {
            // Mode démo hors-ligne — même comportement que signIn
            try? KeychainStore.save(normalized, for: .accessToken)
            currentUser = UserProfile(
                id: "local-\(normalized)",
                email: normalized,
                name: trimmedName.isEmpty ? normalized.components(separatedBy: "@").first ?? "Utilisateur" : trimmedName,
                subscriptionTier: .free,
                subscriptionExpiry: nil
            )
            return true
        }
        do {
            // Le nom part en métadonnée : le trigger `handle_new_user` lit
            // `raw_user_meta_data->>'name'` pour renseigner profiles.name
            // (sans ça, chaque profil était créé avec un nom vide).
            let response = try await client.auth.signUp(
                email: normalized,
                password: password,
                data: ["name": AnyJSON.string(trimmedName)]
            )
            if let session = response.session {
                // Confirmation d'e-mail désactivée : l'utilisateur est déjà
                // authentifié. On réutilise la session du signUp plutôt que
                // d'enchaîner un signIn redondant — lequel échouait et affichait
                // une erreur quand la confirmation d'e-mail était requise.
                try KeychainStore.save(session.accessToken, for: .accessToken)
                await loadProfile(userId: session.user.id, email: normalized)
                return currentUser != nil
            }
            // Confirmation d'e-mail activée : le compte EST bien créé, mais
            // l'adresse doit être validée avant toute connexion. Ce n'est pas une
            // erreur — on l'explique au lieu de laisser remonter un
            // « Email not confirmed » déroutant.
            lastError = "Compte créé. Confirme ton adresse via l'e-mail reçu, puis connecte-toi."
            return false
        } catch {
            lastError = error.localizedDescription
            return false
        }
    }

    func sendPasswordReset(email: String) async throws {
        guard let client else {
            // Demo mode: simulate success
            return
        }
        try await client.auth.resetPasswordForEmail(email)
    }

    func signOut() async {
        if let client {
            try? await client.auth.signOut()
        }
        KeychainStore.clearSession()
        currentUser = nil
    }

    /// Supprime définitivement le compte (Edge Function delete-account) puis
    /// déconnecte localement. Exigence App Store 5.1.1(v).
    func deleteAccount() async -> Bool {
        guard let token = await validAccessToken(), !token.isEmpty else {
            // Mode démo hors-ligne : pas de compte serveur, on déconnecte juste.
            await signOut()
            return true
        }
        var request = URLRequest(url: AppConfiguration.apiBaseURL.appending(path: "/delete-account"))
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        do {
            let (_, response) = try await AppHTTP.session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                lastError = "La suppression du compte a échoué. Réessaie plus tard."
                return false
            }
            await signOut()
            return true
        } catch {
            lastError = error.localizedDescription
            return false
        }
    }

    private func loadProfile(userId: UUID, email: String) async {
        guard let client else { return }
        // L'abonnement (tier/expiry) est décidé EXCLUSIVEMENT côté serveur
        // (webhook RevenueCat → table `profiles`). Le client ne l'écrit jamais.
        do {
            let rows: [ProfileRow] = try await client
                .from("profiles")
                .select()
                .eq("id", value: userId.uuidString)
                .execute()
                .value

            guard let row = rows.first else {
                currentUser = UserProfile(
                    id: userId.uuidString,
                    email: email,
                    name: email.components(separatedBy: "@").first ?? "",
                    subscriptionTier: .free,
                    subscriptionExpiry: nil
                )
                return
            }
            currentUser = UserProfile(
                id: row.id,
                email: row.email,
                name: row.name ?? "",
                subscriptionTier: SubscriptionTier(rawValue: row.subscription_tier ?? "free") ?? .free,
                subscriptionExpiry: row.subscription_expiry.flatMap { ISO8601DateFormatter().date(from: $0) }
            )
        } catch {
            currentUser = UserProfile(
                id: userId.uuidString,
                email: email,
                name: email.components(separatedBy: "@").first ?? "",
                subscriptionTier: .free,
                subscriptionExpiry: nil
            )
        }
    }

    private struct ProfileRow: Decodable {
        let id: String
        let email: String
        let name: String?
        let subscription_tier: String?
        let subscription_expiry: String?
    }
}

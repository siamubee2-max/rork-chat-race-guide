import SwiftUI

// MARK: - Écran de règles communautaires (EULA) — Guideline 1.2

/// Présenté avant tout accès aux espaces communautaires de l'app. L'utilisateur
/// doit accepter les règles, qui affichent explicitement la tolérance zéro pour
/// les contenus offensants.
struct CommunityRulesGate: View {
    @Environment(AppEnvironment.self) private var environment
    @State private var showTerms = false
    @State private var showPrivacy = false

    private var moderation: ModerationStore { environment.moderation }

    private let rules: [(symbol: String, text: String)] = [
        ("hand.raised.fill", String(localized: "community.rules.rule1")),
        ("flag.fill", String(localized: "community.rules.rule2")),
        ("person.fill.xmark", String(localized: "community.rules.rule3")),
        ("checkmark.seal.fill", String(localized: "community.rules.rule4"))
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 8) {
                    Image(systemName: "person.3.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(AppTheme.primary)
                    Text("community.rules.title")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(AppTheme.ivory)
                    Text("community.rules.subtitle")
                        .font(.subheadline)
                        .foregroundStyle(AppTheme.textSecondary)
                }
                .padding(.top, 24)

                VStack(alignment: .leading, spacing: 16) {
                    ForEach(rules, id: \.symbol) { rule in
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: rule.symbol)
                                .font(.system(size: 18))
                                .foregroundStyle(AppTheme.primary)
                                .frame(width: 26)
                            Text(rule.text)
                                .font(.subheadline)
                                .foregroundStyle(AppTheme.ivory)
                            Spacer(minLength: 0)
                        }
                    }
                }

                HStack(spacing: 16) {
                    Button("community.rules.terms") { showTerms = true }
                    Button("community.rules.privacy") { showPrivacy = true }
                }
                .font(.caption.weight(.semibold))
                .tint(AppTheme.primary)

                Button {
                    moderation.acceptTerms()
                } label: {
                    Text("community.rules.accept")
                }
                .buttonStyle(GlassPrimaryButtonStyle())
                .accessibilityIdentifier("moderation.acceptTerms")

                Text("community.rules.footnote")
                    .font(.caption2)
                    .foregroundStyle(AppTheme.textSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
            .padding(24)
        }
        .purrlyScreenBackground()
        .interactiveDismissDisabled(true)
        .sheet(isPresented: $showTerms) { NavigationStack { TermsView() } }
        .sheet(isPresented: $showPrivacy) { NavigationStack { PrivacyView() } }
    }
}

// MARK: - Menu réutilisable Signaler / Bloquer — Guideline 1.2

/// À placer dans un `.contextMenu { … }` ou un `Menu { … }`. N'affiche rien pour
/// le contenu de l'utilisateur courant. « Contenu à moi » = **même identifiant**
/// d'auteur, jamais même nom : un homonyme/usurpateur doit rester signalable.
struct ModerationMenuItems: View {
    let author: ContentAuthor
    let kind: ContentKind
    let itemId: String
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        if !environment.moderation.isOwnContent(authorId: author.id,
                                                currentUserId: environment.auth.currentUser?.id) {
            Button(role: .destructive) {
                Task {
                    await environment.moderation.report(kind: kind, id: itemId, author: author,
                                                        reason: "Contenu inapproprié")
                }
            } label: {
                Label("Signaler ce contenu", systemImage: "flag")
            }
            Button(role: .destructive) {
                environment.moderation.block(author: author)
            } label: {
                Label("Bloquer \(author.name)", systemImage: "person.fill.xmark")
            }
        }
    }
}

/// Attache le menu Signaler/Bloquer uniquement pour le contenu d'un autre
/// utilisateur (rien pour soi-même, évite un menu vide).
private struct ModerationContextMenuModifier: ViewModifier {
    let author: ContentAuthor
    let kind: ContentKind
    let itemId: String
    @Environment(AppEnvironment.self) private var environment

    func body(content: Content) -> some View {
        if environment.moderation.isOwnContent(authorId: author.id,
                                               currentUserId: environment.auth.currentUser?.id) {
            content
        } else {
            content.contextMenu {
                ModerationMenuItems(author: author, kind: kind, itemId: itemId)
            }
        }
    }
}

extension View {
    func moderationContextMenu(author: ContentAuthor, kind: ContentKind, itemId: String) -> some View {
        modifier(ModerationContextMenuModifier(author: author, kind: kind, itemId: itemId))
    }
}

/// Bouton « … » prêt à l'emploi pour une barre d'outils (absent pour son propre contenu).
struct ModerationToolbarMenu: View {
    let author: ContentAuthor
    let kind: ContentKind
    let itemId: String
    @Environment(AppEnvironment.self) private var environment

    var body: some View {
        if !environment.moderation.isOwnContent(authorId: author.id,
                                                currentUserId: environment.auth.currentUser?.id) {
            Menu {
                ModerationMenuItems(author: author, kind: kind, itemId: itemId)
            } label: {
                Image(systemName: "ellipsis.circle")
                    .foregroundStyle(AppTheme.primary)
            }
            .accessibilityLabel("Signaler ou bloquer")
        }
    }
}

import SwiftUI

struct LanguageSelectView: View {
    @Environment(AppEnvironment.self) private var environment

    private let languages: [(code: String, label: String, flag: String)] = [
        ("fr", "Français", "🇫🇷"),
        ("en", "English", "🇬🇧"),
        ("es", "Español", "🇪🇸"),
        ("de", "Deutsch", "🇩🇪"),
    ]

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                VStack(spacing: 12) {
                    Image(systemName: "cat.fill")
                        .font(.system(size: 64))
                        .foregroundStyle(AppTheme.primary)
                        .accessibilityHidden(true)
                    Text("Purrly")
                        .font(.largeTitle.weight(.black))
                        .foregroundStyle(AppTheme.ivory)
                    Text(String(localized: "language.subtitle"))
                        .foregroundStyle(AppTheme.textSecondary)
                        .multilineTextAlignment(.center)
                }

                if #available(iOS 26.0, *) {
                    GlassEffectContainer(spacing: 12) {
                        VStack(spacing: 12) {
                            ForEach(languages, id: \.code) { lang in
                                Button {
                                    select(lang.code)
                                } label: {
                                    // Surface de tap explicite : sans `contentShape`,
                                    // la zone cliquable se limite au texte et au
                                    // chevron, et sur iPad (écran plus large) le tap
                                    // au centre de la rangée tombait à côté.
                                    HStack(spacing: 12) {
                                        Text(lang.flag)
                                            .font(.title2)
                                        Text(lang.label)
                                            .font(.headline)
                                            .foregroundStyle(AppTheme.ivory)
                                        Spacer(minLength: 8)
                                        Image(systemName: "chevron.right")
                                            .foregroundStyle(AppTheme.textMuted)
                                    }
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 12)
                                    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                                    .contentShape(.rect)
                                }
                                .buttonStyle(.plain)
                                .glassEffect(.regular.tint(AppTheme.primary.opacity(0.1)).interactive(), in: .rect(cornerRadius: 16))
                                .accessibilityLabel(lang.label)
                            }
                        }
                    }
                } else {
                    VStack(spacing: 12) {
                        ForEach(languages, id: \.code) { lang in
                            Button(lang.label) { select(lang.code) }
                                .buttonStyle(GlassSecondaryButtonStyle())
                        }
                    }
                }
            }
            .padding(24)
            .purrlyReadableWidth(520)
            .frame(maxWidth: .infinity)
            .containerRelativeFrame(.vertical, alignment: .center)
        }
        .purrlyScreenBackground()
    }

    private func select(_ code: String) {
        UserDefaults.standard.set([code], forKey: "AppleLanguages")
        environment.hasSelectedLanguage = true
    }
}

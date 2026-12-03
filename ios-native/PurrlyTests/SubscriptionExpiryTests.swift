import XCTest
@testable import Purrly

/// Régression M6 (red-team 2026-11-27) : le flag premium de l'UI ignorait
/// `subscriptionExpiry` — un abonnement expiré restait « premium » côté client
/// alors que le serveur le refuse (désaccord UI/serveur après un webhook
/// EXPIRATION manqué).
@MainActor
final class SubscriptionExpiryTests: XCTestCase {

    private func profile(tier: SubscriptionTier, expiry: Date?) -> UserProfile {
        UserProfile(id: "u1", email: "u@x.com", name: "u",
                    subscriptionTier: tier, subscriptionExpiry: expiry)
    }

    func testExpiredSubscriptionIsNotPremium() {
        let sut = profile(tier: .pro, expiry: Date().addingTimeInterval(-3600))
        XCTAssertFalse(sut.isPremiumActive,
                       "Un abonnement expiré ne doit pas être traité comme premium")
    }

    func testFutureSubscriptionIsPremium() {
        let sut = profile(tier: .pro, expiry: Date().addingTimeInterval(3600))
        XCTAssertTrue(sut.isPremiumActive)
    }

    /// Miroir exact de la règle serveur (edge functions) : un palier payant
    /// SANS expiration est considéré expiré — il doit avoir une date valide.
    func testPaidTierWithoutExpiryIsNotPremium() {
        let sut = profile(tier: .pro, expiry: nil)
        XCTAssertFalse(sut.isPremiumActive,
                       "Un palier payant sans expiration est refusé par le serveur — l'UI doit suivre")
    }

    func testFreeTierIsNeverPremium() {
        let sut = profile(tier: .free, expiry: Date().addingTimeInterval(3600))
        XCTAssertFalse(sut.isPremiumActive)
    }
}

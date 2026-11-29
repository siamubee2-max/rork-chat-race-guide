import XCTest
@testable import Purrly

/// Régression M7 (red-team 2026-11-27) : `recordAIMessage()` n'était appelé que
/// par AssistantChatView alors que Insights, Behavior et PhotoAnalyzer puisent
/// dans le même quota serveur de 15/jour — le « X messages restants » mentait.
/// Le comptage est centralisé dans le décorateur, quel que soit l'écran appelant.
@MainActor
final class AIUsageCountingTests: XCTestCase {

    final class SpyAISender: AISending, @unchecked Sendable {
        var shouldFail = false
        struct Boom: Error {}
        func send(messages: [ChatMessage], systemPrompt: String,
                  accessToken: String?) async throws -> String {
            if shouldFail { throw Boom() }
            return "ok"
        }
    }

    final class SpyCounter: AIMessageCounting, @unchecked Sendable {
        var count = 0
        func recordAIMessage() async { count += 1 }
    }

    /// Toute réponse envoyée (chat, insights, comportement, photo) doit
    /// consommer exactement un message du compteur.
    func testSuccessfulSendCountsExactlyOneMessage() async throws {
        let spy = SpyAISender()
        let counter = SpyCounter()
        let sut = CountingAISender(inner: spy, counter: counter)

        _ = try await sut.send(messages: [], systemPrompt: "s", accessToken: "t")

        XCTAssertEqual(counter.count, 1)
    }

    /// Un échec d'envoi ne doit pas fausser le compteur.
    func testFailedSendDoesNotCount() async {
        let spy = SpyAISender()
        spy.shouldFail = true
        let counter = SpyCounter()
        let sut = CountingAISender(inner: spy, counter: counter)

        _ = try? await sut.send(messages: [], systemPrompt: "s", accessToken: "t")

        XCTAssertEqual(counter.count, 0)
    }

    /// Deux envois depuis deux écrans différents = deux messages comptés
    /// (le compteur est global, pas par vue).
    func testTwoSendsFromAnyScreenCountTwoMessages() async throws {
        let spy = SpyAISender()
        let counter = SpyCounter()
        let sut = CountingAISender(inner: spy, counter: counter)

        _ = try await sut.send(messages: [], systemPrompt: "a", accessToken: "t")
        _ = try await sut.send(messages: [], systemPrompt: "b", accessToken: "t")

        XCTAssertEqual(counter.count, 2)
    }
}

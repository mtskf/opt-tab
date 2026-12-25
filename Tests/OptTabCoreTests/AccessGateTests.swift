import OptTabCore
import Testing

struct AccessGateTests {
    private let later = AccessGate.waitingTime + 1

    @Test func allowedAppIsNeverAskedAbout() {
        var gate = AccessGate()
        #expect(gate.decide(bundleID: "a", canAsk: true, isAllowed: true, now: 0) == .allowed)
        #expect(gate.decide(bundleID: nil, canAsk: false, isAllowed: true, now: 0) == .allowed)
    }

    @Test func asksOnceWhileTheUserIsAnsweringAndAgainLater() {
        var gate = AccessGate()
        #expect(gate.decide(bundleID: "a", canAsk: true, isAllowed: false, now: 0)
            == .ask(bundleID: "a", again: false))
        #expect(gate.decide(bundleID: "a", canAsk: true, isAllowed: false, now: 1) == .wait)
        #expect(gate.decide(bundleID: "a", canAsk: true, isAllowed: false, now: later)
            == .ask(bundleID: "a", again: true))
        #expect(gate.decide(bundleID: "a", canAsk: true, isAllowed: false, now: later + 1) == .wait)
    }

    @Test func eachAppIsAskedAboutSeparately() {
        var gate = AccessGate()
        _ = gate.decide(bundleID: "a", canAsk: true, isAllowed: false, now: 0)
        #expect(gate.decide(bundleID: "b", canAsk: true, isAllowed: false, now: 1)
            == .ask(bundleID: "b", again: false))
    }

    @Test func grantTakesEffectAtOnceAndClearsTheHistory() {
        var gate = AccessGate()
        _ = gate.decide(bundleID: "a", canAsk: true, isAllowed: false, now: 0)
        #expect(gate.decide(bundleID: "a", canAsk: true, isAllowed: true, now: 1) == .allowed)
        // Revoked afterwards: this is a first question again.
        #expect(gate.decide(bundleID: "a", canAsk: true, isAllowed: false, now: 2)
            == .ask(bundleID: "a", again: false))
    }

    @Test func appWithoutBundleIdentifierCannotBeAskedAbout() {
        var gate = AccessGate()
        #expect(gate.decide(bundleID: nil, canAsk: true, isAllowed: false, now: 0) == .unavailable)
    }

    /// The agent that shows the question can be in front; that must not open the guide over it.
    @Test func systemAgentWaitsWhileAQuestionIsLikelyOpen() {
        var gate = AccessGate()
        #expect(gate.decide(bundleID: "agent", canAsk: false, isAllowed: false, now: 0) == .unavailable)
        _ = gate.decide(bundleID: "a", canAsk: true, isAllowed: false, now: 0)
        #expect(gate.decide(bundleID: "agent", canAsk: false, isAllowed: false, now: 1) == .wait)
        #expect(gate.decide(bundleID: "agent", canAsk: false, isAllowed: false, now: later) == .unavailable)
    }
}

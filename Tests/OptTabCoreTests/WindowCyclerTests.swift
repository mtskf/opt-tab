import ApplicationServices
import Testing
@testable import OptTabCore

/// Drives the reads against a stand-in app. Its clock moves only while a request is waiting.
struct WindowCyclerTests {
    private final class FakeApp {
        struct Failure {
            var error = AXError.cannotComplete
            var after: TimeInterval
        }

        /// Elements that are never sent a request; the process ids do not have to exist.
        let windows = (1...3).map { AXUIElementCreateApplication(pid_t(900_000 + $0)) }
        /// How long each successful request takes.
        var delay: TimeInterval = 0
        /// Attributes that fail, in every element.
        var failures: [String: Failure] = [:]
        /// Positions of the windows that are dialogs. The second window has the focus, the third is main.
        var dialogs: Set<Int> = []
        /// Positions of the windows that are of another process, and of those whose process is not known.
        var foreign: Set<Int> = [], unknown: Set<Int> = []
        private(set) var requests: [String] = []
        /// The elements that got a request.
        private(set) var asked: Set<AXUIElement> = []
        private var time: TimeInterval = 0

        var listed: [AppWindow] { windows.map { AppWindow(element: $0, pid: 1, isMinimised: false) } }

        var reader: WindowCycler.Reader {
            .init(copy: { self.answer($0, $1) }, now: { self.time }, press: { _ in .failure }, pid: {
                let index = self.windows.firstIndex(of: $0) ?? -1
                return self.unknown.contains(index) ? nil : self.foreign.contains(index) ? 2 : 1
            })
        }

        private func answer(_ element: AXUIElement, _ name: String) -> (error: AXError, value: CFTypeRef?) {
            requests.append(name)
            asked.insert(element)
            if let failure = failures[name] {
                time += failure.after
                return (failure.error, nil)
            }
            time += delay
            let index = windows.firstIndex(of: element)
            switch name {
            case kAXWindowsAttribute: return (.success, windows as CFArray)
            case kAXFocusedWindowAttribute: return (.success, windows[1])
            case kAXMinimizedAttribute: return (.success, false as CFBoolean)
            case kAXSubroleAttribute:
                let isDialog = index.map(dialogs.contains) ?? false
                return (.success, (isDialog ? kAXDialogSubrole : kAXStandardWindowSubrole) as CFString)
            case kAXMainAttribute: return (.success, (index == 2) as CFBoolean)
            case kAXTitleAttribute: return (.success, "W\((index ?? -1) + 1)" as CFString)
            default: return (.attributeUnsupported, nil)
            }
        }
    }

    /// A first read, with no windows seen before.
    private func readWindows(
        _ reader: WindowCycler.Reader
    ) throws -> WindowCycler.Reading {
        var seen: [AXUIElement] = []
        return try WindowCycler.windows(pid: 1, seen: &seen, reader: reader)
    }

    private static let listAttributes = [
        kAXWindowsAttribute, kAXMinimizedAttribute, kAXSubroleAttribute, kAXFocusedWindowAttribute,
        kAXMainAttribute,
    ]

    // MARK: A dialog in front

    @Test func theMainWindowBehindAFocusedDialogIsNotTheFocusedOne() throws {
        let app = FakeApp()
        app.dialogs = [1]
        let read = try readWindows(app.reader)
        #expect(read.all == [app.listed[0], app.listed[2]])
        #expect(read.focused == nil)
        #expect(read.behind == app.listed[2])
    }

    /// From the read to the choice: the user can go from the dialog to the only window.
    @Test(arguments: [true, false])
    func theOnlyWindowBehindAFocusedDialogCanBeChosen(byClick: Bool) throws {
        let app = FakeApp()
        app.dialogs = [0, 1]
        let read = try readWindows(app.reader)
        var state = SwitchState<AppWindow>()
        let began = state.begin(
            pid: 1, windows: read.all, focused: read.focused, behind: read.behind, direction: .next,
            includeMinimised: true, now: 0, isMinimised: \.isMinimised)
        #expect(began)
        #expect(!state.hasCurrent)
        let shown = state.tick(now: 1, optionDown: true, frontmostPID: 1)
        #expect(shown == .showPanel)
        let end = byClick ? state.choose(0) : state.tick(now: 2, optionDown: false, frontmostPID: 1)
        #expect(end == .commit(app.listed[2]))
    }

    // MARK: Windows of another process

    /// An app can answer with any element. The second window has the focus, so that way in is closed too.
    @Test func aWindowOfAnotherProcessIsNeitherListedNorAsked() throws {
        let app = FakeApp()
        app.foreign = [1]
        var seen = [app.windows[1]]
        let read = try WindowCycler.windows(pid: 1, seen: &seen, reader: app.reader)
        #expect(read.all == [app.listed[0], app.listed[2]])
        #expect(read.all.allSatisfy { $0.pid == 1 })
        #expect(read.focused == nil)
        #expect(read.behind == app.listed[2])
        #expect(!app.asked.contains(app.windows[1]))
        #expect(!seen.contains(app.windows[1]))
        // The app's own windows are all known.
        #expect(read.isComplete)
    }

    /// It may be the app's own, so the app cannot be said to have no windows.
    @Test func aWindowOfAnUnknownProcessIsLeftOutAndTheReadIsIncomplete() throws {
        let app = FakeApp()
        app.unknown = [0, 1, 2]
        let read = try readWindows(app.reader)
        #expect(read.all.isEmpty)
        #expect(app.asked.isDisjoint(with: app.windows))
        #expect(!read.isComplete)
    }

    // MARK: Time-outs

    /// The app hangs at some point while the list is read: nothing is asked after the time-out.
    @Test(arguments: listAttributes) func timeoutEndsReadingTheList(attribute: String) {
        let app = FakeApp()
        // The main window is only looked for when no focused window is reported.
        if attribute == kAXMainAttribute {
            app.failures[kAXFocusedWindowAttribute] = .init(error: .noValue, after: 0)
        }
        app.failures[attribute] = .init(after: 1)
        #expect { try readWindows(app.reader) } throws: {
            if case WindowCycler.ReadError.failed = $0 { true } else { false }
        }
        #expect(app.requests.last == attribute)
        #expect(app.requests.filter { $0 == attribute }.count == 1)
    }

    @Test func timeoutLeavesTheRemainingTitlesEmpty() {
        let app = FakeApp()
        var reader = app.reader
        let copy = reader.copy
        // The app answers for the first window, then hangs.
        reader.copy = { element, name in
            if element == app.windows[1] { app.failures[name] = .init(after: 1) }
            return copy(element, name)
        }
        #expect(WindowCycler.titles(of: app.listed, reader: reader) == ["W1", "", ""])
        #expect(app.requests.count == 2)
    }

    /// A time-out can fire a little early; anything quicker than 0.9 s is an ordinary failure.
    @Test(arguments: [(0.9, true), (0.89, false)])
    func failureCountsAsTimeoutFromNineTenthsOfTheLimit(after: TimeInterval, isTimeout: Bool) {
        let titles = FakeApp()
        titles.failures[kAXTitleAttribute] = .init(after: after)
        #expect(WindowCycler.titles(of: titles.listed, reader: titles.reader) == ["", "", ""])
        #expect(titles.requests.count == (isTimeout ? 1 : 3))

        let list = FakeApp()
        list.failures[kAXMinimizedAttribute] = .init(after: after)
        let read = try? readWindows(list.reader)
        #expect(read?.all == (isTimeout ? nil : list.listed))
        #expect(list.requests.filter { $0 == kAXMinimizedAttribute }.count == (isTimeout ? 1 : 3))
    }

    // MARK: Failures that return at once

    @Test func quickFailureKeepsTheRestOfTheList() throws {
        let app = FakeApp()
        app.failures = [kAXMinimizedAttribute: .init(after: 0.01), kAXFocusedWindowAttribute: .init(after: 0.01)]
        let read = try readWindows(app.reader)
        #expect(read.all == app.listed)
        #expect(read.all.allSatisfy { !$0.isMinimised })
        #expect(read.focused == app.listed[2])
        #expect(read.behind == nil)
    }

    @Test func quickFailureOfTheSubroleLeavesTheWindowsOut() throws {
        let app = FakeApp()
        app.failures[kAXSubroleAttribute] = .init(after: 0.01)
        #expect(try readWindows(app.reader).all.isEmpty)
        #expect(app.requests.filter { $0 == kAXSubroleAttribute }.count == 3)
    }

    @Test func quickFailureStillAsksForEveryTitle() {
        let app = FakeApp()
        app.failures[kAXTitleAttribute] = .init(after: 0.01)
        #expect(WindowCycler.titles(of: app.listed, reader: app.reader) == ["", "", ""])
        #expect(app.requests.count == 3)
    }

    @Test func refusalIsToldApartFromFailure() {
        let app = FakeApp()
        app.failures[kAXWindowsAttribute] = .init(error: .apiDisabled, after: 0)
        #expect { try readWindows(app.reader) } throws: {
            if case WindowCycler.ReadError.notAllowed = $0 { true } else { false }
        }
    }

    // MARK: Whether all windows are known

    /// Without windows, only a complete read can say that there are none.
    @Test func aReadWithoutFailuresIsComplete() throws {
        #expect(try readWindows(FakeApp().reader).isComplete)
        let app = FakeApp()
        app.dialogs = [0, 1, 2]
        let read = try readWindows(app.reader)
        #expect(read.all.isEmpty)
        #expect(read.isComplete)
    }

    /// Each can hide a window: one that is here, or one on another Space.
    @Test(arguments: [
        (kAXSubroleAttribute, .cannotComplete, 0.01), (kAXSubroleAttribute, .apiDisabled, 0),
        ("AXFullScreen", .cannotComplete, 1), (kAXMenuBarAttribute, .cannotComplete, 1),
        (kAXMenuBarAttribute, .cannotComplete, 0.01),
    ] as [(String, AXError, TimeInterval)])
    func aFailureMakesTheReadIncomplete(attribute: String, error: AXError, after: TimeInterval) throws {
        let app = FakeApp()
        app.failures[attribute] = .init(error: error, after: after)
        #expect(try !readWindows(app.reader).isComplete)
    }

    /// An app without a menu bar, or an element without the attribute, is nothing unusual.
    @Test(arguments: [AXError.noValue, .attributeUnsupported, .invalidUIElement])
    func aMissingAttributeKeepsTheReadComplete(error: AXError) throws {
        let app = FakeApp()
        app.failures[kAXMenuBarAttribute] = .init(error: error, after: 0)
        #expect(try readWindows(app.reader).isComplete)
    }

    // MARK: Slow answers

    /// Only failures count: an answer that arrives just in time is used, however slow the app is.
    @Test func slowAnswersAreAllUsed() throws {
        let app = FakeApp()
        app.delay = 0.99
        let read = try readWindows(app.reader)
        #expect(read.all == app.listed)
        #expect(read.focused == app.listed[1])
        #expect(WindowCycler.titles(of: read.all, reader: app.reader) == ["W1", "W2", "W3"])
    }

    /// Another error that takes long is not a time-out.
    @Test func slowFailureOfAnotherKindKeepsReading() {
        let app = FakeApp()
        app.failures[kAXTitleAttribute] = .init(error: .failure, after: 1)
        _ = WindowCycler.titles(of: app.listed, reader: app.reader)
        #expect(app.requests.count == 3)
    }
}

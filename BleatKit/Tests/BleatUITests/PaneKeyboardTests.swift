#if canImport(UIKit) && !os(watchOS)
import BleatKit
import SwiftTerm
import SwiftUI
import Testing
import UIKit
@testable import BleatUI

/// The terminal's keyboard goes up and down outside SwiftUI's update pass.
///
/// **Found on a phone, 20 Dec 2026.** Leaving the app with the keyboard up
/// drops the connection, the model turns the keyboard off, and the controller
/// resigned first responder inside `updateUIViewController`. That re-entered
/// the update, which never ended, and iOS killed the app. These hostless
/// tests do not reach the loop itself, so they pin what prevents it: the
/// setter never changes first responder.
@Suite("The terminal's keyboard", .serialized)
@MainActor
struct PaneKeyboardTests {

    /// Waits until `done` holds, or gives up after two seconds.
    private func eventually(_ done: () -> Bool) async {
        for _ in 0..<100 where !done() { try? await Task.sleep(for: .milliseconds(20)) }
    }

    private func pane() throws -> (PaneTerminalController, PaneTerminalView, UIWindow) {
        let controller = PaneTerminalController()
        var ready: TerminalView?
        controller.onReady = { ready = $0 }
        let window = TestWindow.make(frame: CGRect(x: 0, y: 0, width: 393, height: 700))
        window.rootViewController = controller
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        return (controller, try #require(ready as? PaneTerminalView), window)
    }

    @Test("first responder changes after the setter returns, never inside it")
    func movesAfterTheUpdate() async throws {
        let (controller, terminal, window) = try pane()
        defer { window.isHidden = true }

        controller.wantsKeyboard = true
        #expect(!terminal.isFirstResponder, "taken inside the update")
        await eventually { terminal.isFirstResponder }
        #expect(terminal.isFirstResponder)

        controller.wantsKeyboard = false
        #expect(terminal.isFirstResponder, "given up inside the update")
        await eventually { !terminal.isFirstResponder }
        #expect(!terminal.isFirstResponder)
        #expect(!terminal.acceptsKeyboard)
    }

    /// Every change is counted, not only where it ends up: a task per change
    /// that kept its own value would end in the right state too, with the
    /// keyboard flickering on the way (from review). The terminal does the
    /// counting, by reporting focus (`?1004h`) each time first responder moves.
    @Test("the last change wins when it flips before the keyboard moves")
    func lastChangeWins() async throws {
        let (controller, terminal, window) = try pane()
        defer { window.isHidden = true }
        var focus: [String] = []
        controller.onInput = { focus.append(String(decoding: $0, as: UTF8.self)) }
        controller.feedForTesting(Data("\u{1B}[?1004h".utf8))
        // Turning the mode on reports the state it starts in. SwiftTerm hands
        // its replies over a main-actor turn later, so wait for that one
        // before counting.
        await eventually { !focus.isEmpty }
        #expect(focus == ["\u{1B}[I"], "SwiftTerm starts out focused")
        focus.removeAll()

        controller.wantsKeyboard = true
        controller.wantsKeyboard = false
        try await Task.sleep(for: .milliseconds(100))
        #expect(!terminal.isFirstResponder)
        #expect(!terminal.acceptsKeyboard)
        #expect(focus.isEmpty, "on and off again moved the keyboard")

        controller.wantsKeyboard = true
        await eventually { terminal.isFirstResponder && !focus.isEmpty }
        // The count works at all: one move, one report.
        #expect(focus == ["\u{1B}[I"])
        controller.wantsKeyboard = false
        controller.wantsKeyboard = true
        try await Task.sleep(for: .milliseconds(100))
        #expect(terminal.isFirstResponder)
        #expect(focus == ["\u{1B}[I"], "off and on again moved the keyboard")
    }

    /// A finished tap at a fixed place: UIKit offers no way to make a real one.
    private final class FinishedTap: UITapGestureRecognizer {
        var point = CGPoint.zero
        override var state: UIGestureRecognizer.State {
            get { .ended }
            set {}
        }
        override func location(in view: UIView?) -> CGPoint { point }
    }

    /// From review, 20 Dec 2026: SwiftTerm 1.99 gives a tap on a link to the
    /// delegate and does nothing else with it, and ours refuses links, so the
    /// selection stayed up. Runs SwiftTerm's own tap handler.
    @Test("with the keyboard up, a tap on a link still clears the selection")
    func tapOnLinkClearsSelection() async throws {
        let (controller, terminal, window) = try pane()
        defer { window.isHidden = true }
        controller.feedForTesting(Data("https://example.com/a/path\r\n\r\n\r\n$ ".utf8))
        controller.wantsKeyboard = true
        await eventually { terminal.isFirstResponder }
        #expect(terminal.isFirstResponder)

        let tap = FinishedTap()
        let cell = terminal.cellSize
        tap.point = CGPoint(
            x: terminal.bounds.origin.x + 10.5 * cell.width,
            y: terminal.bounds.origin.y + 0.5 * cell.height
        )
        terminal.addGestureRecognizer(tap)
        #expect(terminal.linkRequest(at: tap.point) != nil, "the tap is on a link")

        terminal.selectAll()
        #expect(terminal.selectionActive)
        let handler = NSSelectorFromString("singleTap:")
        try #require(terminal.responds(to: handler), "SwiftTerm renamed its tap handler")
        _ = terminal.perform(handler, with: tap)
        #expect(!terminal.selectionActive)
    }

    /// The way it happened: a live terminal on screen, typing into it, and the
    /// stream under it ends.
    @Test("a dropped connection puts the keyboard down")
    func droppedConnection() async throws {
        let core = HcPaneModelTests.FakeCore()
        let model = HcPaneModel(address: "t5n", open: { core }, report: { _ in })
        let window = TestWindow.make(frame: CGRect(x: 0, y: 0, width: 393, height: 759))
        window.rootViewController = UIHostingController(rootView: PaneSurface(model: model, isActive: true))
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        defer { window.isHidden = true }

        func find(_ view: UIView) -> PaneTerminalView? {
            (view as? PaneTerminalView) ?? view.subviews.lazy.compactMap(find).first
        }
        await eventually { model.phase == .live }
        #expect(model.phase == .live)
        let terminal = try #require(find(window))

        model.setWantsKeyboard(true)
        await eventually { terminal.isFirstResponder }
        #expect(terminal.isFirstResponder)

        await core.close()
        await eventually { !model.wantsKeyboard && !terminal.isFirstResponder }
        guard case .failed = model.phase else {
            Issue.record("expected a failed terminal, got \(model.phase)")
            return
        }
        #expect(!terminal.isFirstResponder)
        await model.close()
    }
}
#endif

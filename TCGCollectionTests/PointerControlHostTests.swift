#if os(macOS)
import AppKit
import SwiftUI
import Testing
@testable import TCGCollection2

/// The stepper under the pointer, in a window off the screen.
@MainActor @Suite(.serialized, .oneWindow) struct PointerControlHostTests: HostTesting {
    @Observable final class Count {
        var value = 2
        var presses = 0
    }

    private struct Cell: View {
        let count: Count
        let canChange: Bool

        var body: some View {
            HStack(alignment: .top, spacing: 16) {
                PointerControl(canChange: canChange) {
                    Button { count.presses += 1 } label: {
                        CardCell(content: CellContent(product: nil, name: "Calm Rune", left: "2", price: nil, isCount: true))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("cell")
                } control: {
                    CountControl(count: count.value, label: "Calm Rune", prefix: "test", key: "") { count.value = $0 }
                }
                .frame(width: 180)
                Color.clear
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Theme.ground)
        }
    }

    private func host(canChange: Bool = true) async throws -> (Host, Count) {
        let count = Count()
        let model = try await model("riftbound", category: 89, screen: "collection", user: #"{"version":1,"collection":[]}"#)
        let host = Host(Cell(count: count, canChange: canChange), model: model)
        try await Task.sleep(for: .milliseconds(500))
        await host.wake()
        return (host, count)
    }

    @Test func thePointerShowsTheStepper() async throws {
        let (host, count) = try await host()
        defer { host.window.close() }
        let cell = try #require(host.frame("cell")), plus = try #require(host.frame("test-plus"), "not there for VoiceOver")
        let foot = CGRect(x: cell.minX + 50, y: cell.maxY - 13, width: 24, height: 12)
        let raised = NSColor(Theme.raised)
        #expect(host.ink(foot, raised, within: 0.03) == nil, "seen without the pointer")
        await host.point(cell.midX, cell.midY)
        host.look("pointer-control")
        #expect(host.ink(foot, raised, within: 0.03) != nil, "not seen under the pointer")
        #expect(host.frame("cell") == cell, "the cell moved")
        await host.point(500, 500)
        #expect(host.ink(foot, raised, within: 0.03) == nil, "it stays without the pointer")
        await host.point(plus.midX, plus.midY)
        await host.click(plus.midX, plus.midY)
        #expect(count.value == 3)
        #expect(count.presses == 0, "the press went to the cell too")
        await host.point(500, 500)
        #expect(host.ink(foot, raised, within: 0.03) == nil, "it stays without the pointer")
        await host.click(cell.midX, cell.midY)
        #expect(count.presses == 1)
    }

    /// `+` goes on while it is held, `−` ends at 0.
    @Test func aHeldButtonRepeats() async throws {
        let (host, count) = try await host()
        defer { host.window.close() }
        let plus = try #require(host.frame("test-plus")), minus = try #require(host.frame("test-minus"))
        await host.point(plus.midX, plus.midY)
        await host.hold(plus.midX, plus.midY)
        #expect(count.value > 4, "one step only")
        await host.hold(minus.midX, minus.midY, for: .seconds(4))
        #expect(count.value == 0)
    }

    @Test func aGameThatCannotChangeKeepsTheCountAndThePrice() async throws {
        let (host, count) = try await host(canChange: false)
        defer { host.window.close() }
        let cell = try #require(host.frame("cell")), plus = try #require(host.frame("test-plus"))
        await host.point(cell.midX, cell.midY)
        #expect(host.ink(CGRect(x: cell.minX + 50, y: cell.maxY - 13, width: 24, height: 12), NSColor(Theme.raised), within: 0.03) == nil)
        await host.click(plus.midX, plus.midY)
        #expect(count.value == 2)
    }
}

extension Host {
    func hold(_ x: CGFloat, _ y: CGFloat, for time: Duration = .milliseconds(1500)) async {
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            Self.post(NSEvent.mouseEvent(with: type, location: CGPoint(x: x, y: window.frame.height - y), modifierFlags: [],
                                         timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                         context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!)
            try? await Task.sleep(for: type == .leftMouseDown ? time : .milliseconds(400))
        }
    }

    /// The pointer goes to `x`, `y` from the window's top left. The window is off the screen, where AppKit's tracking areas say
    /// nothing: its views are told themselves.
    func point(_ x: CGFloat, _ y: CGFloat) async {
        let event = NSEvent.mouseEvent(with: .mouseMoved, location: CGPoint(x: x, y: window.frame.height - y), modifierFlags: [],
                                       timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                       context: nil, eventNumber: 0, clickCount: 0, pressure: 0)!
        func tell(_ view: NSView) {
            for area in view.trackingAreas where area.options.contains(.mouseMoved) {
                guard let owner = area.owner as? NSResponder else { continue }
                func cross(_ type: NSEvent.EventType) -> NSEvent {
                    NSEvent.enterExitEvent(with: type, location: event.locationInWindow, modifierFlags: [], timestamp: event.timestamp,
                                           windowNumber: window.windowNumber, context: nil, eventNumber: 0,
                                           trackingNumber: unsafeBitCast(area, to: Int.self), userData: nil)!
                }
                owner.mouseExited(with: cross(.mouseExited))
                owner.mouseEntered(with: cross(.mouseEntered))
                owner.mouseMoved(with: event)
            }
            view.subviews.forEach(tell)
        }
        window.contentView?.superview.map(tell)
        try? await Task.sleep(for: .milliseconds(300))
    }
}
#endif

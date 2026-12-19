import Foundation
import Testing
@testable import Stash

@Test func convertsCaretOnDisplayAbovePrimary() {
    let bounds = CGRect(x: -50, y: -200, width: 0, height: 16)
    #expect(HistoryPlacement.appKitCaret(bounds, primaryTop: 900) == CGRect(x: -50, y: 1084, width: 0, height: 16))
    #expect(HistoryPlacement.appKitCaret(.zero, primaryTop: 900) == nil)
}

@Test func historyFlipsAboveCaretWhenResultsGrow() {
    let screen = CGRect(x: -1200, y: 100, width: 1200, height: 800)
    let caret = CGRect(x: -40, y: 300, width: 0, height: 20)
    let placement = HistoryPlacement(target: caret, visibleFrame: screen)
    #expect(placement.topLeft(for: CGSize(width: 360, height: 120)) == CGPoint(x: -368, y: 300))
    #expect(placement.topLeft(for: CGSize(width: 360, height: 440)) == CGPoint(x: -368, y: 760))
}

@Test func pointerFallbackStaysInsideVisibleFrame() {
    let placement = HistoryPlacement(target: .zero, visibleFrame: CGRect(x: 0, y: 30, width: 1400, height: 800))
    #expect(placement.topLeft(for: CGSize(width: 360, height: 440)) == CGPoint(x: 8, y: 478))
}

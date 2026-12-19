import Foundation
import Carbon.HIToolbox
import Testing
@testable import Stash

// Look up the installed layouts without changing the user's active input source.
@MainActor @Test func pasteUsesTheCommandMappingOfEachLayout() throws {
    for (id, expected) in [("US", kVK_ANSI_V), ("Dvorak", kVK_ANSI_Period)] {
        let filter = [kTISPropertyInputSourceID as String: "com.apple.keylayout.\(id)"] as CFDictionary
        let inputs = TISCreateInputSourceList(filter, true).takeRetainedValue() as NSArray
        let input = try #require(inputs.firstObject) as! TISInputSource
        #expect(Paster.pasteKey(in: input) == UInt16(expected))
    }
}

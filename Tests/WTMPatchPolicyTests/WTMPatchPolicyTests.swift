import Foundation
import XCTest
@testable import WTMPatchPolicy

final class WTMPatchPolicyTests: XCTestCase {
    private let expectedCombatKeyCodes: Set<Int> = [
        4, 5, 6, 7, 8, 20, 21, 22, 23, 25, 26, 27, 29,
        30, 31, 32, 33, 34, 44, 53, 225
    ]

    func testCombatKeyCodesAreExact() {
        XCTAssertEqual(WTMPatchPolicy.combatKeyCodes, expectedCombatKeyCodes)
        XCTAssertEqual(WTMPatchPolicy.combatKeyCodes.count, 21)
    }

    func testOnlyWTMBundleCanResetCamera() {
        XCTAssertTrue(WTMPatchPolicy.shouldResetCamera(
            bundleIdentifier: "com.gaijin.wtmobile", keyCode: 10))
        XCTAssertFalse(WTMPatchPolicy.shouldResetCamera(
            bundleIdentifier: "com.example.other", keyCode: 10))
        XCTAssertFalse(WTMPatchPolicy.shouldResetCamera(
            bundleIdentifier: nil, keyCode: 10))
    }

    func testCombatKeysAreExcludedForWTM() {
        for keyCode in expectedCombatKeyCodes {
            XCTAssertFalse(WTMPatchPolicy.shouldResetCamera(
                bundleIdentifier: "com.gaijin.wtmobile", keyCode: keyCode),
                           "keyCode \(keyCode) should be excluded")
        }
    }

    func testMouseKeysAreExcludedForWTM() {
        for keyCode in [-1, -2, -3, -4] {
            XCTAssertFalse(WTMPatchPolicy.shouldResetCamera(
                bundleIdentifier: "com.gaijin.wtmobile", keyCode: keyCode))
        }
    }

    func testDefaultKeymapIndexFollowsConfigOrder() {
        let ground = URL(fileURLWithPath: "/tmp/陆战.plist")
        let air = URL(fileURLWithPath: "/tmp/空战.plist")

        XCTAssertEqual(
            WTMPatchPolicy.defaultKeymapIndex(in: [ground, air], defaultKeymap: ground), 0)
        XCTAssertEqual(
            WTMPatchPolicy.defaultKeymapIndex(in: [air, ground], defaultKeymap: ground), 1)
        XCTAssertNil(
            WTMPatchPolicy.defaultKeymapIndex(in: [air], defaultKeymap: ground))
    }
}

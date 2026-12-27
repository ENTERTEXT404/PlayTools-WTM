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

    func testResolvedKeymapIndexKeepsValidIndex() {
        let ground = URL(fileURLWithPath: "/tmp/陆战.plist")
        let air = URL(fileURLWithPath: "/tmp/空战.plist")

        XCTAssertEqual(
            WTMPatchPolicy.resolvedKeymapIndex(
                currentIndex: 1, in: [ground, air], defaultKeymap: ground), 1)
    }

    func testResolvedKeymapIndexFallsBackSafely() {
        let ground = URL(fileURLWithPath: "/tmp/陆战.plist")
        let air = URL(fileURLWithPath: "/tmp/空战.plist")

        XCTAssertEqual(
            WTMPatchPolicy.resolvedKeymapIndex(
                currentIndex: 5, in: [ground, air], defaultKeymap: air), 1)
        XCTAssertEqual(
            WTMPatchPolicy.resolvedKeymapIndex(
                currentIndex: 5, in: [air], defaultKeymap: ground), 0)
        XCTAssertNil(
            WTMPatchPolicy.resolvedKeymapIndex(
                currentIndex: 0, in: [], defaultKeymap: ground))
    }

    func testUnreadableBackupPreservesOriginalData() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let keymapURL = directory.appendingPathComponent("keymap.plist")
        let firstData = Data("unreadable-keymap-1".utf8)
        try firstData.write(to: keymapURL)

        XCTAssertTrue(WTMPatchPolicy.backupUnreadableFile(keymapURL))
        let originalAfterBackup = try Data(contentsOf: keymapURL)
        XCTAssertEqual(originalAfterBackup, firstData)
        let backupURL = keymapURL.appendingPathExtension("unreadable")
        let firstBackup = try Data(contentsOf: backupURL)
        XCTAssertEqual(firstBackup, firstData)

        let secondData = Data("unreadable-keymap-2".utf8)
        try secondData.write(to: keymapURL)
        XCTAssertTrue(WTMPatchPolicy.backupUnreadableFile(keymapURL))
        let secondBackup = try Data(contentsOf: backupURL)
        XCTAssertEqual(secondBackup, secondData)
    }
}

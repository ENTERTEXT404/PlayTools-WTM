import Foundation

enum WTMPatchPolicy {
    static let warThunderMobileBundleIdentifier = "com.gaijin.wtmobile"

    // Keyboard keys excluded from the release-to-reset camera swipe logic.
    // A(4), B(5), C(6), D(7), E(8), Q(20), R(21), S(22), T(23), V(25),
    // W(26), X(27), Z(29), 1(30), 2(31), 3(32), 4(33), 5(34),
    // Space(44), `(53), Lshft(225).
    static let combatKeyCodes: Set<Int> = [
        4, 5, 6, 7, 8, 20, 21, 22, 23, 25, 26, 27, 29,
        30, 31, 32, 33, 34, 44, 53, 225
    ]

    static func shouldResetCamera(bundleIdentifier: String?, keyCode: Int) -> Bool {
        guard bundleIdentifier == warThunderMobileBundleIdentifier else { return false }
        return keyCode >= 0 && !combatKeyCodes.contains(keyCode)
    }

    static func defaultKeymapIndex(in keymapOrder: [URL], defaultKeymap: URL) -> Int? {
        return keymapOrder.firstIndex(of: defaultKeymap)
    }
}

#!/usr/bin/env python3
"""Check the WTM-specific PlayTools patch invariants.

This is intentionally a source-level contract check, not a replacement for
in-game testing. It catches accidental changes to the key list, WTM-only
scope, removed edge experiments, and the set of files modified versus upstream.
"""

from pathlib import Path
import re
import subprocess
import sys


ROOT = Path(__file__).resolve().parents[1]
PLAY_ACTION = ROOT / "PlayTools/Controls/Backend/Action/PlayAction.swift"
POLICY = ROOT / "PlayTools/Controls/Backend/Action/WTMPatchPolicy.swift"
KEYMAPPING = ROOT / "PlayTools/Keymap/Keymapping.swift"

EXPECTED_KEYS = {
    4, 5, 6, 7, 8, 20, 21, 22, 23, 25, 26, 27, 29,
    30, 31, 32, 33, 34, 44, 53, 225,
}

EXPECTED_CHANGED_FILES = {
    "AKPlugin.swift",
    "Package.swift",
    ".github/workflows/build-wtm.yml",
    ".github/workflows/wtm-guards.yml",
    "scripts/check_wtm_patch.py",
    "PlayTools.xcodeproj/project.pbxproj",
    "PlayTools/Controls/ActionDispatcher.swift",
    "PlayTools/Controls/Backend/Action/PlayAction.swift",
    "PlayTools/Controls/Backend/Action/WTMPatchPolicy.swift",
    "PlayTools/Controls/Backend/DebugOverlay/DebugController.swift",
    "PlayTools/Controls/Backend/Toucher.swift",
    "PlayTools/Controls/Frontend/EventAdapter/Controller/Instances/EditorControllerEventAdapter.swift",
    "PlayTools/Controls/Frontend/EventAdapter/Controller/Instances/TouchscreenControllerEventAdapter.swift",
    "PlayTools/Controls/Frontend/EventAdapter/Mouse/Instances/TouchscreenMouseEventAdapter.swift",
    "PlayTools/Editor/Controllers/EditorController.swift",
    "PlayTools/Editor/Views/Elements/ElementView.swift",
    "PlayTools/Keymap/Keymapping.swift",
    "PlayTools/PlaySettings.swift",
    "PlayTools/Utils/Toast.swift",
    "Tests/WTMPatchPolicyTests/WTMPatchPolicyTests.swift",
}

REMOVED_EDGE_SYMBOLS = (
    "stopsAtEdge",
    "isAtEdge",
    "recenterId",
    "recenterTouchId",
    "applyMovement",
)


def changed_files() -> set[str]:
    result = subprocess.run(
        ["git", "-C", str(ROOT), "diff", "--name-only", "upstream/master...HEAD"],
        check=False,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )
    if result.returncode != 0:
        raise RuntimeError(result.stderr.strip() or "git diff failed")
    return set(result.stdout.split())


def main() -> int:
    source = PLAY_ACTION.read_text()
    policy_source = POLICY.read_text()
    keymapping_source = KEYMAPPING.read_text()
    failures: list[str] = []

    match = re.search(
        r"static let combatKeyCodes:\s*Set<Int>\s*=\s*\[(.*?)\]",
        policy_source,
        re.DOTALL,
    )
    keys = [int(value) for value in re.findall(r"\d+", match.group(1))] if match else []
    if len(keys) != 21 or set(keys) != EXPECTED_KEYS:
        failures.append(f"combatKeyCodes mismatch: {sorted(keys)}")
    else:
        print("ok - combatKeyCodes is exactly the expected 21 keys")

    gate = (
        'static let warThunderMobileBundleIdentifier = "com.gaijin.wtmobile"'
        in policy_source
        and "guard bundleIdentifier == warThunderMobileBundleIdentifier else { return false }"
        in policy_source
        and "return keyCode >= 0 && !combatKeyCodes.contains(keyCode)" in policy_source
        and "private static let bundleIdentifier = Bundle.main.bundleIdentifier" in source
        and re.search(
            r"if WTMPatchPolicy\.shouldResetCamera\(\s*"
            r"bundleIdentifier: Self\.bundleIdentifier, keyCode: keyCode\)",
            source,
        )
    )
    if not gate:
        failures.append("WTM-only camera reset guard is missing or changed")
    else:
        print("ok - camera reset is gated to com.gaijin.wtmobile")

    found = [symbol for symbol in REMOVED_EDGE_SYMBOLS if symbol in source]
    if found:
        failures.append("removed edge experiment code reappeared: " + ", ".join(found))
    else:
        print("ok - withdrawn edge experiment code is still absent")

    for invariant in ("idleTicks >= 100", "for delay in [0.008, 0.020]"):
        if invariant not in source:
            failures.append(f"missing SwipeAction invariant: {invariant}")
    if not failures:
        print("ok - SwipeAction idle/fallback timing markers are present")

    data_checks = (
        "WTMPatchPolicy.defaultKeymapIndex(" in keymapping_source
        and "keymapOrder.keys.firstIndex" not in keymapping_source
        and "return resetKeymap(path: path)" not in keymapping_source
        and "backupUnreadableFile(path)" in keymapping_source
        and "data.write(to: path, options: .atomic)" in keymapping_source
        and "data.write(to: configURL, options: .atomic)" in keymapping_source
    )
    if not data_checks:
        failures.append("Keymapping safety invariants are missing or changed")
    else:
        print("ok - Keymapping default order and safe-write invariants are present")

    try:
        actual = changed_files()
    except RuntimeError as error:
        failures.append(f"cannot compare with upstream/master: {error}")
    else:
        if actual != EXPECTED_CHANGED_FILES:
            missing = sorted(EXPECTED_CHANGED_FILES - actual)
            unexpected = sorted(actual - EXPECTED_CHANGED_FILES)
            failures.append(
                f"changed files differ from the allowed patch set; "
                f"missing={missing} unexpected={unexpected}"
            )
        else:
            print("ok - changed files match the allowed patch set")

    if failures:
        print("\nFAIL:")
        for failure in failures:
            print(" - " + failure)
        return 1
    print("\nAll WTM patch invariants passed.")
    return 0


if __name__ == "__main__":
    sys.exit(main())

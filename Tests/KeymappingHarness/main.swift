import Foundation

func require(_ condition: @autoclosure () -> Bool, _ message: String) {
    if !condition() {
        fatalError("FAIL: \(message)")
    }
}

func makeKeymap(version: String = "2.0.0") -> KeymappingData {
    var map = KeymappingData(bundleIdentifier: "com.example.harness")
    map.version = version
    map.buttonModels = [
        Button(
            keyCode: 4,
            keyName: "A",
            transform: KeyModelTransform(size: 100, xCoord: 0.5, yCoord: 0.5))
    ]
    return map
}

func makeTemporaryDirectory() throws -> URL {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("wtm-keymap-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
}

func configURL(in directory: URL) -> URL {
    return directory.appendingPathComponent(".config").appendingPathExtension("plist")
}

func writeKeymap(_ map: KeymappingData, to url: URL) throws {
    let data = try PropertyListEncoder().encode(map)
    try data.write(to: url)
}

func writeConfig(_ config: KeymapConfig, in directory: URL) throws {
    let data = try PropertyListEncoder().encode(config)
    try data.write(to: configURL(in: directory))
}

func testConfigOrderAndSave() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let groundURL = directory.appendingPathComponent("ground.plist")
    let airURL = directory.appendingPathComponent("air.plist")
    try writeKeymap(makeKeymap(), to: groundURL)
    try writeKeymap(makeKeymap(version: "2.0.2"), to: airURL)
    try writeConfig(
        KeymapConfig(defaultKm: airURL, keymapOrder: [groundURL, airURL]),
        in: directory)

    let keymapping = Keymapping(baseKeymapURL: directory)
    require(keymapping.currentKeymapName == "air", "default keymap must follow config order")
    require(keymapping.currentKeymap.version == "2.0.2", "default keymap content mismatch")

    var edited = keymapping.currentKeymap
    edited.version = "2.0.3"
    keymapping.currentKeymap = edited
    require(keymapping.currentKeymap.version == "2.0.3", "cache must update after save")
    let saved = try PropertyListDecoder().decode(
        KeymappingData.self, from: Data(contentsOf: airURL))
    require(saved.version == "2.0.3", "save must persist the new keymap")
}

func testUnreadableKeymapIsPreserved() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let brokenURL = directory.appendingPathComponent("broken.plist")
    let brokenData = Data("not a plist".utf8)
    try brokenData.write(to: brokenURL)
    try writeConfig(
        KeymapConfig(defaultKm: brokenURL, keymapOrder: [brokenURL]),
        in: directory)

    let keymapping = Keymapping(baseKeymapURL: directory)
    let backupURL = brokenURL.appendingPathExtension("unreadable")
    require(FileManager.default.fileExists(atPath: backupURL.path), "backup must exist")
    let originalAfterRead = try Data(contentsOf: brokenURL)
    let backupData = try Data(contentsOf: backupURL)
    require(originalAfterRead == brokenData, "unreadable keymap must not be overwritten")
    require(backupData == brokenData, "backup must match the unreadable keymap")
    require(keymapping.currentKeymap.buttonModels.isEmpty, "unreadable keymap must load empty")
}

func testCorruptConfigFallsBackWithoutCrash() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let groundURL = directory.appendingPathComponent("ground.plist")
    let airURL = directory.appendingPathComponent("air.plist")
    try writeKeymap(makeKeymap(), to: groundURL)
    try writeKeymap(makeKeymap(), to: airURL)
    try writeConfig(
        KeymapConfig(defaultKm: airURL, keymapOrder: [groundURL, airURL]),
        in: directory)

    let keymapping = Keymapping(baseKeymapURL: directory)
    require(keymapping.currentKeymapName == "air", "precondition: second keymap selected")
    let path = configURL(in: directory)
    try Data("not a plist".utf8).write(to: path)
    require(keymapping.currentKeymapName == "default", "corrupt config must reset to default")
    let backupURL = path.appendingPathExtension("unreadable")
    require(FileManager.default.fileExists(atPath: backupURL.path), "config backup must exist")
    require(keymapping.currentKeymap.buttonModels.isEmpty, "recovered keymap must load empty")
}

func testShrunkConfigFallsBackToValidIndex() throws {
    let directory = try makeTemporaryDirectory()
    defer { try? FileManager.default.removeItem(at: directory) }
    let groundURL = directory.appendingPathComponent("ground.plist")
    let airURL = directory.appendingPathComponent("air.plist")
    try writeKeymap(makeKeymap(), to: groundURL)
    try writeKeymap(makeKeymap(), to: airURL)
    try writeConfig(
        KeymapConfig(defaultKm: airURL, keymapOrder: [groundURL, airURL]),
        in: directory)

    let keymapping = Keymapping(baseKeymapURL: directory)
    require(keymapping.currentKeymapName == "air", "precondition: second keymap selected")
    try writeConfig(
        KeymapConfig(defaultKm: groundURL, keymapOrder: [groundURL]),
        in: directory)
    require(keymapping.currentKeymapName == "ground", "shrunk config must select default")
    require(keymapping.currentKeymap.buttonModels.count == 1, "fallback keymap must load")
}

func testMissingDefaultAndReadOnlyDirectoryStops() throws {
    let directory = try makeTemporaryDirectory()
    var permissionsChanged = false
    defer {
        if permissionsChanged {
            try? FileManager.default.setAttributes(
                [.posixPermissions: 0o700], ofItemAtPath: directory.path)
        }
        try? FileManager.default.removeItem(at: directory)
    }
    let groundURL = directory.appendingPathComponent("ground.plist")
    let missingURL = directory.appendingPathComponent("missing.plist")
    try writeKeymap(makeKeymap(), to: groundURL)
    try writeConfig(
        KeymapConfig(defaultKm: missingURL, keymapOrder: [groundURL]),
        in: directory)
    try FileManager.default.setAttributes(
        [.posixPermissions: 0o500], ofItemAtPath: directory.path)
    permissionsChanged = true

    let keymapping = Keymapping(baseKeymapURL: directory)
    require(keymapping.currentKeymapName == "ground", "missing default must not recurse")
    require(!FileManager.default.fileExists(atPath: missingURL.path),
            "write failure must not create the missing keymap")
}

func run() throws {
    try testConfigOrderAndSave()
    try testUnreadableKeymapIsPreserved()
    try testCorruptConfigFallsBackWithoutCrash()
    try testShrunkConfigFallsBackToValidIndex()
    try testMissingDefaultAndReadOnlyDirectoryStops()
}

do {
    try run()
    print("Keymapping behavior checks passed")
} catch {
    fatalError("Keymapping behavior checks failed: \(error)")
}

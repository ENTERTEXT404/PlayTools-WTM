//
//  Keymapping.swift
//  PlayTools
//
//  Created by 이승윤 on 2022/08/29.
//

import Foundation

let keymap = Keymapping.shared

class Keymapping {
    static let shared = Keymapping()

    let bundleIdentifier = Bundle.main.infoDictionary?["CFBundleIdentifier"] as? String ?? ""

    private var keymapIdx: Int
    public var currentKeymap: KeymappingData {
        get {
            let currentURL = currentKeymapURL
            if let cached = keymapOrder[currentURL] {
                return cached
            }
            let map = getKeymap(path: currentURL)
            keymapOrder[currentURL] = map
            return map
        }
        set {
            setKeymap(path: currentKeymapURL, map: newValue)
        }
    }

    private let baseKeymapURL: URL
    private let configURL: URL
    private var keymapOrder: [URL: KeymappingData] = [:]

    public var keymapConfig: KeymapConfig {
        get {
            do {
                let data = try Data(contentsOf: configURL)
                return try PropertyListDecoder().decode(KeymapConfig.self, from: data)
            } catch {
                print("[PlayTools] Failed to decode config url: \(error)")
                WTMPatchPolicy.backupUnreadableFile(configURL)
                return resetConfig()
            }
        }
        set {
            let encoder = PropertyListEncoder()
            encoder.outputFormat = .xml

            do {
                let data = try encoder.encode(newValue)
                try data.write(to: configURL, options: .atomic)
            } catch {
                print("[PlayTools] Keymapping encode failed: \(error)")
            }
        }
    }

    public var currentKeymapURL: URL {
        let config = keymapConfig
        guard let index = WTMPatchPolicy.resolvedKeymapIndex(
            currentIndex: keymapIdx, in: config.keymapOrder,
            defaultKeymap: config.defaultKm) else {
            keymapIdx = 0
            return config.defaultKm
        }
        keymapIdx = index
        return config.keymapOrder[index]
    }

    public var currentKeymapName: String {
        currentKeymapURL.deletingPathExtension().lastPathComponent
    }

    init(baseKeymapURL: URL? = nil) {
        let defaultBaseKeymapURL =
            URL(fileURLWithPath: "/Users/\(NSUserName())/Library/Containers/io.playcover.PlayCover")
                .appendingPathComponent("Keymapping")
                .appendingPathComponent(bundleIdentifier)
        self.baseKeymapURL = baseKeymapURL ?? defaultBaseKeymapURL
        configURL = self.baseKeymapURL
            .appendingPathComponent(".config")
            .appendingPathExtension("plist")

        keymapIdx = 0

        loadKeymapData()
    }

    private func constructKeymapPath(name: String) -> URL {
        baseKeymapURL.appendingPathComponent(name).appendingPathExtension("plist")
    }

    private func loadKeymapData() {
        if !FileManager.default.fileExists(atPath: baseKeymapURL.path) {
            do {
                try FileManager.default.createDirectory(
                    atPath: baseKeymapURL.path,
                    withIntermediateDirectories: true,
                    attributes: [:])
            } catch {
                print("[PlayTools] Failed to create Keymapping directory: \(error)")
            }
        }

        let config = keymapConfig
        keymapOrder.removeAll()

        for keymapPath in config.keymapOrder {
            keymapOrder[keymapPath] = getKeymap(path: keymapPath)
        }

        if let defaultKmIdx = WTMPatchPolicy.defaultKeymapIndex(
            in: config.keymapOrder, defaultKeymap: config.defaultKm) {
            keymapIdx = defaultKmIdx
        } else {
            setKeymap(path: config.defaultKm, map: KeymappingData(bundleIdentifier: bundleIdentifier))
            let refreshedConfig = keymapConfig
            keymapIdx = WTMPatchPolicy.defaultKeymapIndex(
                in: refreshedConfig.keymapOrder,
                defaultKeymap: refreshedConfig.defaultKm) ?? 0
        }
    }

    private func getKeymap(path: URL) -> KeymappingData {
        do {
            let data = try Data(contentsOf: path)
            let map = try PropertyListDecoder().decode(KeymappingData.self, from: data)
            return map
        } catch {
            print("[PlayTools] Keymapping decode failed: \(error)")
            WTMPatchPolicy.backupUnreadableFile(path)
        }

        return KeymappingData(bundleIdentifier: bundleIdentifier)
    }

    @discardableResult
    private func setKeymap(path: URL, map: KeymappingData) -> Bool {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .xml

        do {
            let data = try encoder.encode(map)
            try data.write(to: path, options: .atomic)
            keymapOrder[path] = map

            if !keymapConfig.keymapOrder.contains(path) {
                keymapConfig.keymapOrder.append(path)
            }
            return true
        } catch {
            print("[PlayTools] Keymapping encode failed: \(error)")
            return false
        }
    }

    public func nextKeymap() {
        let count = keymapConfig.keymapOrder.count
        guard count > 0 else {
            keymapIdx = 0
            return
        }
        keymapIdx = (keymapIdx + 1) % count
    }

    public func previousKeymap() {
        let count = keymapConfig.keymapOrder.count
        guard count > 0 else {
            keymapIdx = 0
            return
        }
        keymapIdx = (keymapIdx - 1 + count) % count
    }

    @discardableResult
    private func resetConfig() -> KeymapConfig {
        let defaultURL = constructKeymapPath(name: "default")

        keymapConfig = KeymapConfig(defaultKm: defaultURL, keymapOrder: [defaultURL])

        return keymapConfig
    }

}

struct KeymappingData: Codable {
    var buttonModels: [Button] = []
    var draggableButtonModels: [Button] = []
    var joystickModel: [Joystick] = []
    var mouseAreaModel: [MouseArea] = []
    var bundleIdentifier: String
    var version = "2.0.0"
}

struct KeymapConfig: Codable {
    var defaultKm: URL
    var keymapOrder: [URL]
}

// CharacterStore.swift
// Keeps characters shared from CharacterTuner, and the jump feel tuned for each.

import Combine
import Foundation
import UniformTypeIdentifiers

extension UTType {
    static let gameCharacter = UTType(importedAs: "visceralorigami.gamecharacter")
}

/// A character from a .gamecharacter file that the app keeps.
struct ImportedCharacter: Identifiable {
    let loaded: LoadedSet
    /// The same skin until a newer copy of the character arrives.
    let skin: CharacterSkin

    /// Stays the same when the character is shared again.
    var id: UUID { loaded.set.id }

    init(_ loaded: LoadedSet) {
        self.loaded = loaded
        skin = .sprites(loaded)
    }
}

/// Each character is a folder named after its ID, laid out like the shared file.
final class CharacterStore: ObservableObject {
    @Published private(set) var characters: [ImportedCharacter] = []

    private let folder: URL
    private let files = FileManager.default

    init(folder: URL = .applicationSupportDirectory.appendingPathComponent("Characters", isDirectory: true)) {
        self.folder = folder
        let saved = (try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        characters = saved.compactMap { url in
            guard url.pathExtension == "gamecharacter" else { return nil }
            return (try? LoadedSet.read(from: url)).map(ImportedCharacter.init)
        }
        sort()
    }

    // MARK: - Characters

    /// Keeps a copy of a shared character. A newer copy replaces the old one but
    /// keeps the jump feel tuned here.
    @discardableResult
    func add(from url: URL) throws -> ImportedCharacter {
        let loaded = try LoadedSet.read(from: url)
        let id = loaded.set.id

        // Copies only the files a character needs, and nothing changes unless all of it works.
        let copy = files.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).gamecharacter")
        defer { try? files.removeItem(at: copy) }
        let atlas = copy.appendingPathComponent(loaded.set.atlas)
        try files.createDirectory(at: atlas, withIntermediateDirectories: true)
        try copyFile("set.json", from: url, to: copy, limit: 1_000_000)
        try copyFile("character.json", from: url, to: copy, limit: 5_000_000)
        for sprite in loaded.set.spriteNames {
            for scale in ["", "@2x", "@3x"] {
                try copyFile("\(sprite)\(scale).png", from: url.appendingPathComponent(loaded.set.atlas), to: atlas,
                             limit: 10_000_000)
            }
        }
        if let feel = feel(for: id) ?? readFeel(in: url) {
            try JSONEncoder().encode(feel).write(to: copy.appendingPathComponent(Self.feelFile))
        }
        let character = ImportedCharacter(try LoadedSet.read(from: copy))

        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        let home = home(of: id)
        if files.fileExists(atPath: home.path) {
            _ = try files.replaceItemAt(home, withItemAt: copy)
        } else {
            try files.moveItem(at: copy, to: home)
        }
        characters.removeAll { $0.id == id }
        characters.append(character)
        sort()
        return character
    }

    func delete(_ id: UUID) throws {
        try files.removeItem(at: home(of: id))
        characters.removeAll { $0.id == id }
    }

    /// A copy to share, named after the character and including its jump feel.
    func fileToShare(_ character: ImportedCharacter) throws -> URL {
        let shared = files.temporaryDirectory.appendingPathComponent("Shared", isDirectory: true)
        try files.createDirectory(at: shared, withIntermediateDirectories: true)
        let name = character.loaded.set.atlas.dropLast(".atlas".count)
        let url = shared.appendingPathComponent("\(name).gamecharacter")
        if files.fileExists(atPath: url.path) { try files.removeItem(at: url) }
        try files.copyItem(at: home(of: character.id), to: url)
        return url
    }

    // MARK: - Jump feel

    private static let feelFile = "feel.json"

    func feel(for id: UUID) -> JumpParams? { readFeel(in: home(of: id)) }

    func saveFeel(_ params: JumpParams, for id: UUID) throws {
        guard params != feel(for: id) else { return }
        try JSONEncoder().encode(params).write(to: home(of: id).appendingPathComponent(Self.feelFile), options: .atomic)
    }

    /// Unusable settings are ignored rather than stopping the character from opening.
    private func readFeel(in character: URL) -> JumpParams? {
        let url = character.appendingPathComponent(Self.feelFile)
        guard isPlainFile(url, limit: 100_000), let data = try? Data(contentsOf: url),
              let params = try? JSONDecoder().decode(JumpParams.self, from: data), params.isInRange else { return nil }
        return params
    }

    // MARK: - Files

    private func home(of id: UUID) -> URL {
        folder.appendingPathComponent("\(id.uuidString).gamecharacter", isDirectory: true)
    }

    private func sort() {
        characters.sort { ($0.loaded.set.name, $0.id.uuidString) < ($1.loaded.set.name, $1.id.uuidString) }
    }

    /// Skips files that aren't there. Links and oversized files are left behind too.
    private func copyFile(_ name: String, from source: URL, to destination: URL, limit: Int) throws {
        let url = source.appendingPathComponent(name)
        guard isPlainFile(url, limit: limit) else { return }
        try files.copyItem(at: url, to: destination.appendingPathComponent(name))
    }

    private func isPlainFile(_ url: URL, limit: Int) -> Bool {
        let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        return values?.isRegularFile == true && (values?.fileSize ?? .max) <= limit
    }
}

extension JumpParams {
    /// Whether every setting is one the sliders could have made.
    var isInRange: Bool {
        (0...10).contains(squatFrames) && (4...30).contains(ascentFrames) && (0...8).contains(apexFrames)
            && (4...30).contains(descentFrames) && (1...10).contains(landingFrames)
            && (10...500).contains(jumpHeight)
            && (0.5...1).contains(squatScale) && (1...2).contains(launchScale) && (0.3...1).contains(landScale)
            && (1...10).contains(coyoteFrames) && (1...10).contains(bufferFrames)
            && (1...3).contains(fallMult) && (0.1...1).contains(apexGravFactor)
            && (0...30).contains(floatFrames) && (1...6).contains(bounceCount)
            && (0.25...1).contains(doubleJumpHeightFactor)
    }
}

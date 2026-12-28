// PlaybackSet.swift
//
// Reads the sprites and timing inside a shared .gamecharacter file.
// This file is identical in CharacterTuner and JumpTuner. Change both together.

import SpriteKit
import UIKit

/// The contents of `set.json`.
struct PlaybackSet: Codable, Equatable {
    static let currentFormat = 1

    var formatVersion = Self.currentFormat
    var id: UUID
    var name: String
    var atlas: String
    /// Width and height of every sprite, in points.
    var canvas: [Double]
    /// Where the feet are, from 0 to 1 across and up the canvas.
    var anchor: [Double]
    /// Ground speed at which the walk's feet don't slide, in points per second.
    var walkSpeed: Double
    /// Ground speed at which the run plays at its normal pace.
    var runSpeed: Double
    /// Ground speed at which a walk becomes a run.
    var walkToRunAt: Double
    var neutral: String
    var idle: [IdleLoop]
    /// Neutral stand to the walk's first frame.
    var start: Clip
    var walk: Clip
    /// Walk to the neutral stand.
    var stop: Transition
    /// Walk to the same frame of the walk, facing the other way.
    var turn: Transition
    /// Walk to the same footfall of the run. Played backwards to slow down.
    var walkToRun: Transition
    var run: Clip
    var standingJump: JumpPoses
    var runningJump: JumpPoses

    struct IdleLoop: Codable, Equatable {
        var name: String
        var weight: Double
        var frames: [Frame]
    }

    struct Clip: Codable, Equatable {
        var frames: [Frame]
        /// Frames in which a foot lands: the first foot, then the other.
        var contacts: [Int]?
    }

    /// A movement that can begin on either foot.
    struct Transition: Codable, Equatable {
        /// Begins as the first foot lands.
        var a: [Frame]
        /// Begins as the other foot lands.
        var b: [Frame]
        /// In a turn, the first frame that faces the new way.
        var flipAt: Int?
    }

    /// The sprite for each phase of a jump.
    struct JumpPoses: Codable, Equatable {
        var squat, ascending, apex, descending, landing: String

        var all: [String] { [squat, ascending, apex, descending, landing] }
    }

    /// Stored as ["sprite_name", hold]. Holds are frames at 60 per second.
    struct Frame: Codable, Equatable {
        var sprite: String
        var hold: Int

        init(_ sprite: String, _ hold: Int) { self.sprite = sprite; self.hold = hold }

        init(from decoder: Decoder) throws {
            var values = try decoder.unkeyedContainer()
            sprite = try values.decode(String.self)
            hold = try values.decode(Int.self)
        }

        func encode(to encoder: Encoder) throws {
            var values = encoder.unkeyedContainer()
            try values.encode(sprite)
            try values.encode(hold)
        }
    }

    private var transitions: [Transition] { [stop, turn, walkToRun] }
    /// Every sequence of frames, none of which may be empty.
    var sequences: [[Frame]] {
        idle.map(\.frames) + [start, walk, run].map(\.frames) + transitions.flatMap { [$0.a, $0.b] }
    }
    var allFrames: [Frame] { sequences.flatMap { $0 } }
    var spriteNames: Set<String> {
        Set(allFrames.map(\.sprite)).union(standingJump.all + runningJump.all + [neutral])
    }
    var canvasSize: CGSize { CGSize(width: canvas[0], height: canvas[1]) }
    var anchorPoint: CGPoint { CGPoint(x: anchor[0], y: anchor[1]) }

    /// Picks an idle loop by weight, avoiding an immediate repeat when it can.
    /// `roll` is a random number from 0 up to 1.
    func nextIdle(after previous: Int?, roll: Double) -> Int {
        let choices = idle.indices.filter { idle.count == 1 || $0 != previous }
        var remaining = roll * choices.reduce(0) { $0 + idle[$1].weight }
        for index in choices {
            remaining -= idle[index].weight
            if remaining < 0 { return index }
        }
        return choices.last ?? 0
    }
}

/// A shared character that has been checked and is ready to play.
struct LoadedSet {
    let set: PlaybackSet
    let atlas: SKTextureAtlas

    /// Don't use the texture's own size: an atlas built at run time ignores @2x
    /// and @3x, so it reports pixels. `makeSprite()` sets the right size.
    func texture(_ name: String) -> SKTexture { atlas.textureNamed(name) }

    /// A sprite in the neutral pose, standing on its own position.
    func makeSprite() -> SKSpriteNode {
        let sprite = SKSpriteNode(texture: texture(set.neutral), size: set.canvasSize)
        sprite.anchorPoint = set.anchorPoint
        return sprite
    }

    /// Plays frames once at their own pace, keeping the sprite's size.
    func action(for frames: [PlaybackSet.Frame]) -> SKAction {
        // Not `setTexture(_:resize: false)`: it resizes to the pixel size anyway.
        .sequence(frames.flatMap { frame -> [SKAction] in
            [.setTexture(texture(frame.sprite)), .wait(forDuration: Double(frame.hold) / 60)]
        })
    }

    enum ReadError: LocalizedError, Equatable {
        case notACharacter
        case noSprites
        case newerVersion
        case invalid(String)

        var errorDescription: String? {
            switch self {
            case .notACharacter: "This isn't a character file."
            case .noSprites:     "This character has no sprites yet. Share it from CharacterTuner first."
            case .newerVersion:  "This character needs a newer version of the app."
            case .invalid(let detail): "This character file is damaged: \(detail)."
            }
        }
    }

    /// Loads and checks a file. Files can come from anyone, so nothing in them is trusted.
    static func read(from url: URL, preferredScale: Int = 3) throws -> LoadedSet {
        let files = FileManager.default
        var isFolder: ObjCBool = false
        guard files.fileExists(atPath: url.path, isDirectory: &isFolder), isFolder.boolValue else {
            throw ReadError.notACharacter
        }
        let setURL = url.appendingPathComponent("set.json")
        guard files.fileExists(atPath: setURL.path) else {
            let isCharacter = files.fileExists(atPath: url.appendingPathComponent("character.json").path)
            throw isCharacter ? ReadError.noSprites : ReadError.notACharacter
        }

        let set = try decode(readFile(setURL, limit: 1_000_000))
        try check(set)

        let atlasURL = url.appendingPathComponent(set.atlas)
        try rejectLink(atlasURL)
        var images: [String: UIImage] = [:]
        for name in set.spriteNames {
            images[name] = try image(name, in: atlasURL, canvas: set.canvasSize, preferredScale: preferredScale)
        }
        return LoadedSet(set: set, atlas: SKTextureAtlas(dictionary: images))
    }

    // MARK: - Checks

    private static func decode(_ data: Data) throws -> PlaybackSet {
        struct Header: Decodable { let formatVersion: Int }
        guard let header = try? JSONDecoder().decode(Header.self, from: data) else {
            throw ReadError.invalid("unreadable set.json")
        }
        guard header.formatVersion <= PlaybackSet.currentFormat else { throw ReadError.newerVersion }
        do {
            return try JSONDecoder().decode(PlaybackSet.self, from: data)
        } catch {
            throw ReadError.invalid("unreadable set.json")
        }
    }

    private static func check(_ set: PlaybackSet) throws {
        func require(_ condition: Bool, _ detail: String) throws {
            if !condition { throw ReadError.invalid(detail) }
        }
        try require(set.canvas.count == 2 && set.canvas.allSatisfy { (1...512).contains($0) }, "bad sprite size")
        try require(set.anchor.count == 2 && set.anchor.allSatisfy { (0...1).contains($0) }, "bad anchor")
        try require((1...10_000).contains(set.walkSpeed), "bad walk speed")
        try require((1...10_000).contains(set.runSpeed), "bad run speed")
        try require((1...10_000).contains(set.walkToRunAt), "bad changeover speed")
        try require(set.atlas.hasSuffix(".atlas") && isSafe(String(set.atlas.dropLast(6))), "bad atlas name")
        try require(set.spriteNames.allSatisfy(isSafe), "bad sprite name")
        try require(set.allFrames.count <= 512, "too many frames")
        try require(set.allFrames.allSatisfy { (1...600).contains($0.hold) }, "bad frame time")
        try require(!set.idle.isEmpty, "no idle")
        try require(set.sequences.allSatisfy { !$0.isEmpty }, "a movement has no frames")
        try require(set.idle.allSatisfy { $0.weight > 0 && $0.weight <= 1000 }, "bad idle weight")
        for clip in [set.walk, set.run] {
            try require((clip.contacts ?? []).allSatisfy(clip.frames.indices.contains), "bad footfall")
        }
        try require((0...min(set.turn.a.count, set.turn.b.count)).contains(set.turn.flipAt ?? 0), "bad turn")
    }

    /// Allows only plain names, so a file can't point outside itself.
    nonisolated private static func isSafe(_ name: String) -> Bool {
        (1...64).contains(name.count) && name.utf8.allSatisfy {
            (UInt8(ascii: "a")...UInt8(ascii: "z")).contains($0)
                || (UInt8(ascii: "0")...UInt8(ascii: "9")).contains($0) || $0 == UInt8(ascii: "_")
        }
    }

    private static func image(_ name: String, in atlas: URL, canvas: CGSize, preferredScale: Int) throws -> UIImage {
        for scale in [preferredScale, 3, 2, 1] {
            let url = atlas.appendingPathComponent(name + (scale == 1 ? "" : "@\(scale)x") + ".png")
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            guard let image = UIImage(data: try readFile(url, limit: 10_000_000), scale: CGFloat(scale)),
                  image.size == canvas else { throw ReadError.invalid("bad sprite \(name)") }
            return image
        }
        throw ReadError.invalid("missing sprite \(name)")
    }

    private static func readFile(_ url: URL, limit: Int) throws -> Data {
        try rejectLink(url)
        let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
        guard size <= limit else { throw ReadError.invalid("\(url.lastPathComponent) is too large") }
        return try Data(contentsOf: url)
    }

    private static func rejectLink(_ url: URL) throws {
        if try url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == true {
            throw ReadError.invalid("\(url.lastPathComponent) is a link")
        }
    }
}

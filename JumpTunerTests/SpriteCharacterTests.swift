import SpriteKit
import Testing
import UIKit
@testable import JumpTuner

@MainActor
struct SpriteCharacterTests {
    private func makeFile(walkSpeed: Double = 30) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).gamecharacter")
        let atlas = url.appendingPathComponent("bot.atlas")
        try FileManager.default.createDirectory(at: atlas, withIntermediateDirectories: true)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        for name in ["bot_neutral", "bot_idle_01_01", "bot_walk_01", "bot_walk_02"] {
            let image = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 40), format: format).image {
                UIColor.orange.setFill()
                $0.fill(CGRect(x: 5, y: 5, width: 10, height: 30))
            }
            try image.pngData()!.write(to: atlas.appendingPathComponent("\(name)@3x.png"))
        }
        // Written out by hand, so a change to the format breaks this test.
        let step = #"{"a":[["bot_walk_01",5]],"b":[["bot_walk_02",5]],"flipAt":1}"#
        let jump = #"{"squat":"bot_neutral","ascending":"bot_neutral","apex":"bot_neutral","descending":"bot_neutral","landing":"bot_neutral"}"#
        let json = """
        {"formatVersion":1,"id":"6E0B7C0E-3C1D-4C56-9C58-2F6E2B0C9A11","name":"Bot","atlas":"bot.atlas",
         "canvas":[20,40],"anchor":[0.5,0.1],"walkSpeed":\(walkSpeed),"runSpeed":120,"walkToRunAt":79,"neutral":"bot_neutral",
         "idle":[{"name":"Breathing","weight":1,"frames":[["bot_idle_01_01",10]]}],
         "start":{"frames":[["bot_walk_01",5]]},"stop":\(step),"turn":\(step),"walkToRun":\(step),
         "run":{"frames":[["bot_walk_01",3],["bot_walk_02",3]],"contacts":[0,1]},
         "standingJump":\(jump),"runningJump":\(jump),
         "walk":{"frames":[["bot_walk_01",5],["bot_walk_02",5]],"contacts":[0,1]}}
        """
        try Data(json.utf8).write(to: url.appendingPathComponent("set.json"))
        return url
    }

    private func sprite(_ node: SpriteCharacterNode) -> SKSpriteNode { node.children[0] as! SKSpriteNode }

    @Test func opensAFileAtTheRightSize() throws {
        let node = SpriteCharacterNode(try LoadedSet.read(from: makeFile()))
        #expect(sprite(node).size == CGSize(width: 20, height: 40))
        #expect(abs(sprite(node).anchorPoint.y - 0.1) < 0.0001)
    }

    /// Walks, runs or stands for a while, as the scene would drive it.
    private func drive(_ node: SpriteCharacterNode, at speed: CGFloat, for seconds: Double) -> CGFloat {
        var velocity: CGFloat = 0
        for _ in 0..<Int(seconds * 60) { velocity = node.move(at: speed, for: 1.0 / 60) }
        return velocity
    }

    @Test func walksRunsAndStops() throws {
        let node = SpriteCharacterNode(try LoadedSet.read(from: makeFile()))
        #expect(drive(node, at: 40, for: 1) == 40)
        #expect(node.movement == .walk)
        #expect(drive(node, at: 180, for: 1) == 180)
        #expect(node.movement == .run)
        #expect(drive(node, at: 0, for: 2) == 0)
        #expect(node.movement == .idle)
        #expect(sprite(node).size == CGSize(width: 20, height: 40))
    }

    @Test func playsItsTurnInsteadOfFlipping() throws {
        let node = SpriteCharacterNode(try LoadedSet.read(from: makeFile()))
        _ = drive(node, at: 40, for: 1)
        #expect(node.move(at: -40, for: 1.0 / 60) > 0)
        #expect(sprite(node).xScale == 1)
        #expect(drive(node, at: -40, for: 1) == -40)
        #expect(sprite(node).xScale == -1)
        node.standStill()
        #expect(sprite(node).xScale == 1 && node.movement == .idle)
    }

    @Test func jumpsThenResumes() throws {
        let node = SpriteCharacterNode(try LoadedSet.read(from: makeFile()))
        _ = drive(node, at: 40, for: 1)
        for phase in [JumpPhase.squat, .ascending, .apex, .descending, .landing] {
            node.setPhase(phase, duration: 0)
            #expect(node.movement == .jump)
        }
        node.setPhase(.idle, duration: 0)
        #expect(node.movement == .walk)
    }

    @Test func theSceneFollowsTheCharactersOwnSpeed() throws {
        let loaded = try LoadedSet.read(from: makeFile())
        let scene = JumpScene(size: CGSize(width: 800, height: 400))
        SKView(frame: CGRect(x: 0, y: 0, width: 800, height: 400)).presentScene(scene)
        scene.setCharacter(.sprites(loaded))
        let home = scene.currentCharacterX
        var time = 1.0
        func run(_ seconds: Double) { for _ in 0..<Int(seconds * 60) { time += 1.0 / 60; scene.update(time) } }
        scene.setMoveDirection(0.2)
        run(1)
        scene.setMoveDirection(0)
        let released = scene.currentCharacterX
        run(1)
        // It takes its last step instead of stopping dead, then stays put.
        #expect(released > home && scene.currentCharacterX > released)
        let stopped = scene.currentCharacterX
        run(1)
        #expect(scene.currentCharacterX == stopped)
        scene.clearManualMovement()
        run(1)
        #expect(scene.currentCharacterX == home)

        scene.startAutoRun()
        run(1)
        scene.stopAutoRun()
        run(1)
        #expect(scene.currentCharacterX == home)
    }

    // MARK: - Keeping characters

    private func makeStore() -> (store: CharacterStore, folder: URL) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        return (CharacterStore(folder: folder), folder)
    }

    @Test func keepsCharactersAndTheirFeelAfterQuitting() throws {
        let (store, folder) = makeStore()
        let character = try store.add(from: makeFile())
        var feel = JumpParams.defaults
        feel.jumpHeight = 123
        try store.saveFeel(feel, for: character.id)

        let reopened = CharacterStore(folder: folder)
        #expect(reopened.characters.map(\.id) == [character.id])
        #expect(reopened.feel(for: character.id) == feel)
        try reopened.delete(character.id)
        #expect(CharacterStore(folder: folder).characters.isEmpty)
    }

    @Test func sharingAgainReplacesTheSpritesButKeepsTheFeel() throws {
        let (store, _) = makeStore()
        let first = try store.add(from: makeFile())
        var feel = JumpParams.defaults
        feel.jumpHeight = 123
        try store.saveFeel(feel, for: first.id)
        let newer = try makeFile(walkSpeed: 55)
        try JSONEncoder().encode(JumpParams.defaults).write(to: newer.appendingPathComponent("feel.json"))
        let second = try store.add(from: newer)
        #expect(store.characters.count == 1)
        #expect(store.characters[0].loaded.set.walkSpeed == 55)
        #expect(second.skin.id != first.skin.id)
        #expect(store.feel(for: first.id) == feel)
    }

    @Test func aDamagedCopyChangesNothing() throws {
        let (store, folder) = makeStore()
        try store.add(from: makeFile())
        #expect(throws: LoadedSet.ReadError.self) { try store.add(from: makeFile(walkSpeed: 0)) }
        #expect(CharacterStore(folder: folder).characters[0].loaded.set.walkSpeed == 30)
    }

    @Test func sharesTheCharacterWithItsFeel() throws {
        let (store, _) = makeStore()
        let file = try makeFile()
        try Data("{\"poses\":true}".utf8).write(to: file.appendingPathComponent("character.json"))
        try Data("not needed".utf8).write(to: file.appendingPathComponent("extra.txt"))
        let character = try store.add(from: file)
        var feel = JumpParams.defaults
        feel.jumpHeight = 77
        try store.saveFeel(feel, for: character.id)

        let shared = try store.fileToShare(character)
        #expect(shared.lastPathComponent == "bot.gamecharacter")
        #expect(try FileManager.default.contentsOfDirectory(atPath: shared.path).sorted()
                == ["bot.atlas", "character.json", "feel.json", "set.json"])
        #expect(try makeStore().store.add(from: shared).loaded.set == character.loaded.set)
        let other = makeStore().store
        try other.add(from: shared)
        #expect(other.feel(for: character.id) == feel)
    }

    @Test func ignoresFeelThatTheSlidersCouldNotMake() throws {
        let (store, _) = makeStore()
        let file = try makeFile()
        var feel = JumpParams.defaults
        feel.bounceCount = 1e12
        try JSONEncoder().encode(feel).write(to: file.appendingPathComponent("feel.json"))
        let character = try store.add(from: file)
        #expect(store.feel(for: character.id) == nil)
        #expect(JumpParams.defaults.isInRange)
        for _ in 0..<200 { #expect(JumpParams.randomized().isInRange) }
    }

    @Test func refusesADamagedFile() throws {
        #expect(throws: LoadedSet.ReadError.invalid("bad walk speed")) {
            try LoadedSet.read(from: makeFile(walkSpeed: 0))
        }
    }

    @Test func idlePicksByWeightWithoutRepeating() throws {
        var set = try LoadedSet.read(from: makeFile()).set
        #expect(set.nextIdle(after: 0, roll: 0.9) == 0)
        set.idle = [1, 3].map { .init(name: "", weight: $0, frames: set.idle[0].frames) }
        #expect(set.nextIdle(after: nil, roll: 0.2) == 0)
        #expect(set.nextIdle(after: nil, roll: 0.3) == 1)
        #expect(set.nextIdle(after: 1, roll: 0.99) == 0)
    }
}

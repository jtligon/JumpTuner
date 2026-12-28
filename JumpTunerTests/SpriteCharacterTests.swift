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

    @Test func walkKeepsPaceWithTheGround() throws {
        let node = SpriteCharacterNode(try LoadedSet.read(from: makeFile()))
        node.setRunning(true)
        node.setRunGroundSpeed(60)
        #expect(sprite(node).action(forKey: "movement")?.speed == 2)
    }

    @Test func keepsWalkingWhenTheSceneClearsActions() throws {
        let node = SpriteCharacterNode(try LoadedSet.read(from: makeFile()))
        node.setRunning(true)
        node.removeAllActions()
        #expect(sprite(node).hasActions())
    }

    @Test func holdsStillInTheAirThenResumes() throws {
        let node = SpriteCharacterNode(try LoadedSet.read(from: makeFile()))
        node.setRunning(true)
        node.setPhase(.ascending, duration: 0)
        #expect(!sprite(node).hasActions())
        node.setPhase(.idle, duration: 0)
        #expect(sprite(node).hasActions())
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

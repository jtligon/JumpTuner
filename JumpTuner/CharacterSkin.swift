// CharacterSkin.swift
// Protocol + registry for swappable jump characters.

import SpriteKit

/// An SKNode subclass that knows how to animate itself per jump phase.
protocol CharacterNode: SKNode {
    func setPhase(_ phase: JumpPhase, duration: TimeInterval)
    /// Starts or stops the character's run animation. Must be safe to call every frame.
    func setRunning(_ running: Bool)
    /// Paces the run animation to the character's speed in points per second.
    /// Must be safe to call every frame.
    func setRunGroundSpeed(_ speed: CGFloat)
    /// Moves for one frame at a wanted speed in points per second, where negative
    /// is left. Returns the speed to cross the ground at, which can lag behind
    /// while a character starts, stops or turns.
    func move(at speed: CGFloat, for seconds: TimeInterval) -> CGFloat
    /// Stands facing right at once, without playing a stop or a turn.
    func standStill()
}

extension CharacterNode {
    func setPhase(_ phase: JumpPhase) { setPhase(phase, duration: 0.08) }
    /// Characters without a run animation keep their standing pose.
    func setRunning(_ running: Bool) {}
    func setRunGroundSpeed(_ speed: CGFloat) {}
    /// Characters without their own movements turn and change speed at once.
    func move(at speed: CGFloat, for seconds: TimeInterval) -> CGFloat {
        // The stride keeps pace with the ground: a light joystick push walks,
        // a full push sprints.
        setRunGroundSpeed(abs(speed))
        setRunning(speed != 0)
        if speed != 0 { xScale = speed < 0 ? -1 : 1 }
        return speed
    }
    func standStill() {
        setRunning(false)
        xScale = 1
    }
}

/// Describes one swappable character skin.
struct CharacterSkin: Identifiable {
    let id: String
    let name: String
    let make: () -> any CharacterNode

    /// Renders the character's standing pose for use as a picker icon.
    func makeThumbnail() -> UIImage? {
        let view = SKView(frame: CGRect(x: 0, y: 0, width: 64, height: 64))
        guard let texture = view.texture(from: make()) else { return nil }
        return UIImage(cgImage: texture.cgImage())
    }

    static let builtIn: [CharacterSkin] = [.robot, .rabbit, .pirate]

    static let robot  = CharacterSkin(id: "robot",  name: "Robot",  make: RobotNode.init)
    static let rabbit = CharacterSkin(id: "rabbit", name: "Rabbit", make: RabbitNode.init)
    static let pirate = CharacterSkin(id: "pirate", name: "Pirate", make: PirateNode.init)

    /// Playground-generated image → simple single-sprite with tilt.
    static func generated(image: UIImage, name: String) -> CharacterSkin {
        CharacterSkin(id: "gen-\(UUID().uuidString)", name: name) {
            GeneratedCharacterNode(image: image)
        }
    }

    /// Sprites from a .gamecharacter file made in CharacterTuner. Each copy gets
    /// its own ID, so sharing a character again shows the new sprites.
    static func sprites(_ loaded: LoadedSet) -> CharacterSkin {
        CharacterSkin(id: "character-\(UUID().uuidString)", name: loaded.set.name) {
            SpriteCharacterNode(loaded)
        }
    }

    /// Raw photo → segmented skeletal puppet via Vision (BodyPoseProcessor).
    static func fromPhoto(image: UIImage, name: String) -> CharacterSkin {
        CharacterSkin(id: "photo-\(UUID().uuidString)", name: name) {
            SkeletalCharacterNode(image: image)
        }
    }
}

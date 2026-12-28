// SpriteCharacterNode.swift
// A character that plays the sprites in a shared .gamecharacter file.

import SpriteKit

final class SpriteCharacterNode: SKNode, CharacterNode {

    private let loaded: LoadedSet
    /// Turned by the player, so the scene can still scale this node.
    private let sprite: SKSpriteNode
    private var player: MovementPlayer
    private var input: Double = 0
    /// The pose to hold during a jump, or nil on the ground.
    private var jump: KeyPath<PlaybackSet.JumpPoses, String>?

    var movement: MovementPlayer.Movement { player.movement }

    init(_ loaded: LoadedSet) {
        self.loaded = loaded
        sprite = loaded.makeSprite()
        player = MovementPlayer(loaded.set)
        super.init()
        addChild(sprite)
        advance(by: 0)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    // MARK: - CharacterNode

    func setPhase(_ phase: JumpPhase, duration: TimeInterval) {
        jump = switch phase {
        case .idle: nil
        case .squat: \.squat
        case .ascending: \.ascending
        case .apex: \.apex
        case .descending: \.descending
        case .landing: \.landing
        }
        advance(by: 0)
    }

    func move(at speed: CGFloat, for seconds: TimeInterval) -> CGFloat {
        input = Double(speed)
        advance(by: seconds)
        return CGFloat(player.velocity)
    }

    func standStill() {
        input = 0
        player = MovementPlayer(loaded.set)
        advance(by: 0)
    }

    // MARK: - Playback

    private func advance(by seconds: TimeInterval) {
        player.update(by: seconds, input: input, jump: jump)
        // Assigning the texture keeps the sprite's size.
        sprite.texture = loaded.texture(player.sprite)
        sprite.xScale = player.facesLeft ? -1 : 1
    }
}

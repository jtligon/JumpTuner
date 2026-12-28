// SpriteCharacterNode.swift
// A character that plays the sprites in a shared .gamecharacter file.

import SpriteKit

final class SpriteCharacterNode: SKNode, CharacterNode {

    private enum Movement { case idle, walking, jumping }

    private let loaded: LoadedSet
    /// Holds the animation, so the scene can clear this node's own actions safely.
    private let sprite: SKSpriteNode
    private var movement: Movement?
    private var isRunning = false
    private var isInJump = false
    private var walkRate: CGFloat = 1

    private static let actionKey = "movement"

    init(_ loaded: LoadedSet) {
        self.loaded = loaded
        sprite = loaded.makeSprite()
        super.init()
        addChild(sprite)
        refresh()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not supported") }

    // MARK: - CharacterNode

    /// Holds the neutral pose in the air until files carry jump poses.
    func setPhase(_ phase: JumpPhase, duration: TimeInterval) {
        isInJump = phase != .idle
        refresh()
    }

    func setRunning(_ running: Bool) {
        isRunning = running
        refresh()
    }

    func setRunGroundSpeed(_ speed: CGFloat) {
        walkRate = max(abs(speed) / CGFloat(loaded.set.walkSpeed), RunCycle.minimumPlaybackRate)
        if movement == .walking { sprite.action(forKey: Self.actionKey)?.speed = walkRate }
    }

    // MARK: - Playback

    private func refresh() {
        let next: Movement = isInJump ? .jumping : isRunning ? .walking : .idle
        guard next != movement else { return }
        movement = next
        sprite.removeAction(forKey: Self.actionKey)
        switch next {
        case .idle:
            playIdle(after: nil)
        case .walking:
            sprite.run(.repeatForever(loaded.action(for: loaded.set.walk.frames)), withKey: Self.actionKey)
            sprite.action(forKey: Self.actionKey)?.speed = walkRate
        case .jumping:
            sprite.texture = loaded.texture(loaded.set.neutral)
        }
    }

    /// Plays one idle loop, then picks another.
    private func playIdle(after previous: Int?) {
        let index = loaded.set.nextIdle(after: previous, roll: .random(in: 0..<1))
        sprite.run(.sequence([
            loaded.action(for: loaded.set.idle[index].frames),
            .run { [weak self] in
                guard let self, self.movement == .idle else { return }
                self.playIdle(after: index)
            }
        ]), withKey: Self.actionKey)
    }
}

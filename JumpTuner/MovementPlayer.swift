// MovementPlayer.swift
//
// Chooses which sprite to show from speed, direction and jumps.
// Written to be shared with JumpTuner, so it uses only PlaybackSet.

import Foundation

struct MovementPlayer {
    enum Movement: Equatable {
        case idle, start, walk, stop, turn, walkToRun, run, runToWalk, jump
    }

    /// Running drops back to walking this far below the changeover speed, so it
    /// doesn't flicker at the boundary.
    static let runMargin = 10.0
    /// Keeps the legs visibly moving on the lightest joystick push.
    static let minimumRate = 0.2

    let set: PlaybackSet
    private(set) var movement = Movement.idle
    private(set) var sprite: String
    private(set) var facesLeft = false
    /// How fast the character should cross the ground, in points per second.
    /// Follows the input, but slows down and turns along with the poses.
    private(set) var velocity = 0.0

    private var frames: [PlaybackSet.Frame] = []
    private var index = 0
    /// How long the current frame has been shown, in 60ths of a second.
    private var elapsed = 0.0
    /// Whether the current transition began on the other foot.
    private var isOtherFoot = false
    private var idleLoop: Int?
    private var jumpPoses: PlaybackSet.JumpPoses
    private var input = 0.0
    private let roll: () -> Double

    /// - Parameter roll: Random numbers from 0 up to 1, for choosing idle loops.
    init(_ set: PlaybackSet, roll: @escaping () -> Double = { .random(in: 0..<1) }) {
        self.set = set
        self.roll = roll
        sprite = set.neutral
        jumpPoses = set.standingJump
        playIdle()
    }

    /// Moves time forward.
    /// - Parameters:
    ///   - input: Wanted speed in points per second. Negative is left.
    ///   - jump: The jump phase to show, or nil on the ground.
    mutating func update(by seconds: Double, input: Double, jump: KeyPath<PlaybackSet.JumpPoses, String>? = nil) {
        self.input = input
        if let jump {
            if movement != .jump {
                jumpPoses = isStandingStill ? set.standingJump : set.runningJump
                movement = .jump
            }
            faceInput()
            sprite = jumpPoses[keyPath: jump]
            velocity = input
            return
        }
        if movement == .jump { land() }
        if movement == .idle, input != 0 { playStart() }

        // Long gaps, such as returning from the background, don't need catching up.
        var time = min(max(seconds, 0), 0.25) * 60
        while true {
            let needed = (Double(frames[index].hold) - elapsed) / rate
            guard time >= needed else {
                elapsed += time * rate
                break
            }
            time -= needed
            nextFrame()
        }
        sprite = frames[index].sprite
        velocity = currentVelocity
    }

    /// Faces the other way at once. Only from a standstill; a moving character
    /// turns when its input changes direction.
    mutating func turnOnTheSpot() {
        if movement == .idle { facesLeft.toggle() }
    }

    // MARK: - Choosing what comes next

    /// Whether the input asks to go the way the character isn't facing.
    private var isReversing: Bool { input != 0 && (input < 0) != facesLeft }
    private var isStandingStill: Bool { input == 0 && (movement == .idle || movement == .stop) }

    private mutating func faceInput() {
        if input != 0 { facesLeft = input < 0 }
    }

    private mutating func land() {
        if input == 0 {
            playIdle()
        } else if abs(input) >= set.walkToRunAt {
            play(.run, set.run.frames)
        } else {
            play(.walk, set.walk.frames)
        }
    }

    private mutating func nextFrame() {
        index += 1
        elapsed = 0
        if index == frames.count { finish() }
        if movement == .turn, index == set.turn.flipAt { facesLeft.toggle() }
        if movement == .walk || movement == .run { chooseAtFootfall() }
    }

    private mutating func finish() {
        switch movement {
        case .idle:
            playIdle()
        case .stop:
            input == 0 ? playIdle() : playStart()
        case .start:
            play(.walk, set.walk.frames)
        case .turn:
            if (set.turn.flipAt ?? frames.count) >= frames.count { facesLeft.toggle() }
            play(.walk, set.walk.frames, at: footfall(in: set.walk))
        case .runToWalk:
            play(.walk, set.walk.frames, at: footfall(in: set.walk))
        case .walkToRun:
            play(.run, set.run.frames, at: footfall(in: set.run))
        case .walk, .run, .jump:
            index = 0
        }
    }

    /// Stopping, turning and changing pace all wait for a foot to land.
    private mutating func chooseAtFootfall() {
        let contacts = (movement == .walk ? set.walk : set.run).contacts ?? [0]
        guard elapsed == 0, let foot = contacts.firstIndex(of: index) else { return }
        let otherFoot = foot % 2 == 1

        if movement == .run {
            if input == 0 || isReversing || abs(input) < set.walkToRunAt - Self.runMargin {
                play(.runToWalk, set.walkToRun, otherFoot, backwards: true)
            }
        } else if input == 0 {
            play(.stop, set.stop, otherFoot)
        } else if isReversing {
            play(.turn, set.turn, otherFoot)
            if set.turn.flipAt == 0 { facesLeft.toggle() }
        } else if abs(input) >= set.walkToRunAt {
            play(.walkToRun, set.walkToRun, otherFoot)
        }
    }

    // MARK: - Playing

    private mutating func play(_ next: Movement, _ frames: [PlaybackSet.Frame], at index: Int = 0) {
        movement = next
        self.frames = frames
        self.index = index
        elapsed = 0
    }

    private mutating func play(_ next: Movement, _ transition: PlaybackSet.Transition, _ otherFoot: Bool,
                               backwards: Bool = false) {
        isOtherFoot = otherFoot
        let frames = otherFoot ? transition.b : transition.a
        play(next, backwards ? frames.reversed() : frames)
    }

    private mutating func playStart() {
        faceInput()
        play(.start, set.start.frames)
    }

    private mutating func playIdle() {
        let next = set.nextIdle(after: idleLoop, roll: roll())
        idleLoop = next
        play(.idle, set.idle[next].frames)
    }

    /// Where a cycle picks up after a transition, so the same foot is landing.
    private func footfall(in clip: PlaybackSet.Clip) -> Int {
        let contacts = clip.contacts ?? []
        if isOtherFoot, contacts.count > 1 { return contacts[1] }
        return contacts.first ?? 0
    }

    // MARK: - Speed

    /// Speed while walking or running. Keeps going at a natural pace until the
    /// foot lands when asked to stop or turn.
    private var pace: Double {
        if input != 0, !isReversing { return abs(input) }
        return movement == .run ? set.runSpeed : set.walkSpeed
    }

    private var rate: Double {
        switch movement {
        case .walk: max(pace / set.walkSpeed, Self.minimumRate)
        case .run: max(pace / set.runSpeed, Self.minimumRate)
        default: 1
        }
    }

    private var currentVelocity: Double {
        let total = Double(frames.reduce(0) { $0 + $1.hold })
        let shown = Double(frames[..<index].reduce(0) { $0 + $1.hold }) + elapsed
        let progress = shown / total
        let forward = facesLeft ? -1.0 : 1.0
        switch movement {
        case .idle: return 0
        case .start: return forward * abs(input) * progress
        case .walk, .run: return forward * pace
        case .stop: return forward * set.walkSpeed * (1 - progress)
        case .turn:
            // Slows to the flip, then speeds up the other way.
            let flip = Double(frames.prefix(set.turn.flipAt ?? frames.count).reduce(0) { $0 + $1.hold }) / total
            let share = progress < flip ? 1 - progress / flip : (progress - flip) / max(1 - flip, 0.001)
            return forward * set.walkSpeed * share
        case .walkToRun, .runToWalk:
            if input != 0, !isReversing { return input }
            return forward * (set.walkToRunAt + (set.walkSpeed - set.walkToRunAt) * progress)
        case .jump: return input
        }
    }
}

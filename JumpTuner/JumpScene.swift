// JumpScene.swift
// Jump cycle driven entirely by SKAction sequences — no physics, no contact detection.

import SpriteKit
import UIKit

final class JumpScene: SKScene {

    // MARK: - Nodes

    private var character: SKNode!
    private var characterNode: (any CharacterNode)!
    private var groundNode: SKNode!

    // MARK: - State

    var params: JumpParams = .defaults {
        didSet {
            if showPlatforms { updatePlatformNodes() }
            if isJumping { restartJump() }
        }
    }
    var showPlatforms: Bool = false {
        didSet {
            updatePlatformNodes()
            if isJumping { restartJump() }
        }
    }

    private var platformNodes: [SKNode] = []
    var isLooping: Bool = false
    var isAutoRunning: Bool = false
    var showFloatingText: Bool = true
    /// Keeps floating labels clear of the Dynamic Island in landscape.
    var floatingTextRightInset: CGFloat = 0

    private let impactFeedback = UIImpactFeedbackGenerator(style: .heavy)

    private var isJumping = false
    private var hasUsedDoubleJump = false
    private let groundY: CGFloat = 36
    private let characterSize = CGSize(width: 36, height: 48)
    private var lastUpdateTime: TimeInterval = 0
    private let autoRunSpeed: CGFloat = 120  // pts/sec
    private var floatingTextCeilingY: CGFloat = 0
    private let moveSpeed: CGFloat = 180     // pts/sec
    private let moveEdgeMargin: CGFloat = 24
    private var moveDirection: CGFloat = 0
    /// Where the on-screen controls left the character, if they've moved it.
    private var manualX: CGFloat?
    private var starFieldSize: CGSize = .zero

    // MARK: - Scene setup

    override func didMove(to view: SKView) {
        backgroundColor = UIColor(red: 0.05, green: 0.07, blue: 0.18, alpha: 1)
        physicsWorld.gravity = .zero
        impactFeedback.prepare()
        setupStars()
        setupGround()
        setupCharacter()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        repositionNodes()
    }

    override func update(_ currentTime: TimeInterval) {
        guard character != nil else { return }
        // The stride keeps pace with the ground: a light joystick push walks,
        // a full push sprints.
        let groundSpeed = isAutoRunning ? autoRunSpeed : abs(moveDirection) * moveSpeed
        characterNode.setRunGroundSpeed(groundSpeed)
        characterNode.setRunning(groundSpeed > 0)
        defer { lastUpdateTime = currentTime }
        guard lastUpdateTime > 0 else { return }
        // Capped so a stall (backgrounding, rotation) can't teleport the character.
        let dt = min(CGFloat(currentTime - lastUpdateTime), 0.1)

        if isAutoRunning {
            character.position.x += dt * autoRunSpeed
            if character.position.x > size.width + 20 {
                character.position.x = -20
            }
        } else if moveDirection != 0 {
            let x = clampedToMoveRange(character.position.x + moveDirection * moveSpeed * dt)
            character.position.x = x
            manualX = x
            characterNode.xScale = moveDirection < 0 ? -1 : 1
        }
    }

    // MARK: - Public interface

    /// Moves the character while held: -1 is left, 1 is right, 0 stops.
    func setMoveDirection(_ direction: CGFloat) {
        moveDirection = direction
    }

    /// Stops any movement and returns the character to its usual spot.
    func clearManualMovement() {
        moveDirection = 0
        manualX = nil
        characterNode?.xScale = 1
        guard character != nil, !isAutoRunning else { return }
        character.position.x = homeX
    }

    var currentCharacterX: CGFloat { character.position.x }

    func triggerJump() {
        if isJumping {
            let canDoubleJump = (params.features.doubleJump || moveDirection != 0) && !hasUsedDoubleJump
            if canDoubleJump {
                performDoubleJump()
            } else {
                restartJump()
            }
        } else {
            startJump()
        }
    }

    func startAutoRun() {
        isAutoRunning = true
        lastUpdateTime = 0
    }

    func stopAutoRun() {
        isAutoRunning = false
        if !isJumping {
            character.position.x = homeX
        }
    }

    func stopJumping() {
        character.removeAllActions()
        characterNode.removeAllActions()
        isJumping = false
        hasUsedDoubleJump = false
        isLooping = false
        character.position = CGPoint(x: homeX, y: characterRestY)
        character.xScale = 1
        character.yScale = 1
        characterNode.setPhase(.idle)
    }

    func setCharacter(_ skin: CharacterSkin) {
        characterNode?.removeFromParent()
        let newNode = skin.make()
        newNode.position = CGPoint(x: 0, y: 0)
        character.addChild(newNode)
        characterNode = newNode
        characterNode.setPhase(.idle)
        if isJumping { restartJump() }
    }

    // MARK: - Layout helpers

    private var characterX: CGFloat { size.width * 0.3 }
    private var homeX: CGFloat { manualX ?? characterX }

    private func clampedToMoveRange(_ x: CGFloat) -> CGFloat {
        min(max(x, moveEdgeMargin), max(size.width - moveEdgeMargin, moveEdgeMargin))
    }

    // character origin at feet level; visual nodes have feet at y=0 in local space
    private var characterRestY: CGFloat { groundY + 2 }

    private func scaledHeight() -> CGFloat {
        let groundClearance: CGFloat = 60
        let maxPixels = max(size.height - characterRestY - groundClearance, 80)
        return CGFloat(params.jumpHeight / 500.0) * maxPixels
    }

    private func repositionNodes() {
        groundNode?.position = CGPoint(x: size.width / 2, y: groundY)
        if groundNode != nil, size != starFieldSize {
            children.filter { $0.name == Self.starName }.forEach { $0.removeFromParent() }
            setupStars()
        }
        manualX = manualX.map(clampedToMoveRange)
        if showPlatforms { updatePlatformNodes() }
        guard !isAutoRunning else { return }
        if !isJumping {
            character?.position = CGPoint(x: homeX, y: characterRestY)
        } else {
            character?.position.x = homeX
        }
    }

    // MARK: - Platforms

    /// Platforms sit at 38% and 75% of the jump height, under wherever the
    /// character currently jumps from.
    private func updatePlatformNodes() {
        platformNodes.forEach { $0.removeFromParent() }
        platformNodes = []
        guard showPlatforms, size.width > 0, character != nil else { return }
        let h = scaledHeight()
        let x = isAutoRunning ? characterX : homeX
        addPlatformNode(x: x, y: characterRestY + h * 0.38, width: 96)
        addPlatformNode(x: x, y: characterRestY + h * 0.75, width: 96)
    }

    private func addPlatformNode(x: CGFloat, y: CGFloat, width: CGFloat) {
        let node = SKShapeNode(rectOf: CGSize(width: width, height: 4))
        node.fillColor = UIColor(red: 0.35, green: 0.75, blue: 0.50, alpha: 0.90)
        node.strokeColor = .clear
        node.position = CGPoint(x: x, y: y)
        addChild(node)
        platformNodes.append(node)
    }

    // MARK: - Setup

    private static let starName = "star"

    /// Stars are laid out for the current screen shape, so this runs again on rotation.
    private func setupStars() {
        starFieldSize = size
        for _ in 0..<45 {
            let star = SKShapeNode(circleOfRadius: CGFloat.random(in: 0.5...1.5))
            star.name = Self.starName
            star.zPosition = -1
            star.fillColor = .white
            star.strokeColor = .clear
            star.alpha = CGFloat.random(in: 0.3...0.8)
            star.position = CGPoint(
                x: CGFloat.random(in: 0...max(size.width, 1)),
                y: CGFloat.random(in: size.height * 0.1...size.height)
            )
            let travel = SKAction.moveBy(x: -max(size.width, 375), y: 0, duration: Double.random(in: 12...20))
            let reset  = SKAction.moveBy(x:  max(size.width, 375), y: 0, duration: 0)
            star.run(.repeatForever(.sequence([travel, reset])))
            addChild(star)
        }
    }

    private func setupGround() {
        groundNode = SKNode()
        groundNode.position = CGPoint(x: size.width / 2, y: groundY)
        // Wider than any screen, so it still reaches both edges after rotating.
        let line = SKShapeNode(rectOf: CGSize(width: 4000, height: 3))
        line.fillColor = UIColor(red: 0.4, green: 0.5, blue: 0.6, alpha: 1)
        line.strokeColor = .clear
        groundNode.addChild(line)
        addChild(groundNode)
    }

    private func setupCharacter() {
        character = SKNode()
        character.position = CGPoint(x: characterX, y: characterRestY)
        let defaultNode = RobotNode()
        defaultNode.position = CGPoint(x: 0, y: 0)
        character.addChild(defaultNode)
        characterNode = defaultNode
        addChild(character)
    }

    // MARK: - Haptics

    private func fireHaptic() {
        impactFeedback.impactOccurred()
        impactFeedback.prepare()
    }

    // MARK: - Floating param text

    private static let floatingLabelName = "floatingParamLabel"

    /// Starts a label level with the sprite and scrolls it up to the top of the
    /// jump. Labels that start at the top keep drifting up past it.
    private func spawnFloatingLabel(_ text: String) {
        let spriteMidY = character.position.y + characterSize.height / 2
        let onScreen = children.filter { $0.name == Self.floatingLabelName }.map(\.frame)

        let label = SKLabelNode(text: text)
        label.name = Self.floatingLabelName
        label.fontSize = 11
        label.fontColor = SKColor(red: 0.85, green: 1.0, blue: 0.85, alpha: 1)
        label.fontName = "Menlo-Bold"
        label.horizontalAlignmentMode = .right
        label.verticalAlignmentMode = .center
        label.alpha = 0.9
        label.position = CGPoint(
            x: FloatingTextLayout.rightEdge(
                forLabelAt: spriteMidY,
                screenRight: size.width - 14 - floatingTextRightInset,
                existing: onScreen
            ),
            y: spriteMidY
        )
        addChild(label)

        let target = FloatingTextLayout.riseTarget(
            fromY: spriteMidY, ceiling: floatingTextCeilingY, screenHeight: size.height
        )
        let rise   = SKAction.moveTo(y: target, duration: 1.6)
        rise.timingMode = .easeOut
        let fade   = SKAction.fadeOut(withDuration: 1.6)
        label.run(.sequence([.group([rise, fade]), .removeFromParent()]))
    }

    private func spawnPhaseLabels(_ phase: JumpPhase) -> SKAction {
        .run { [weak self] in
            guard let self, showFloatingText else { return }
            for event in phase.paramEvents(for: params) {
                spawnFloatingLabel(event.formatted)
            }
        }
    }

    /// Sets where this jump's labels stop: level with the sprite at its peak.
    private func updateFloatingTextCeiling(peakY: CGFloat) {
        floatingTextCeilingY = FloatingTextLayout.ceiling(
            peakY: peakY, spriteHeight: characterSize.height, screenHeight: size.height
        )
    }

    // MARK: - Jump

    private func startJump() {
        isJumping = true
        let config = JumpPhysicsConfig(params: params, scaledHeight: scaledHeight())
        let restY  = characterRestY
        let peakY  = restY + scaledHeight()
        runJumpSequence(config: config, restY: restY, peakY: peakY)
    }

    private func restartJump() {
        character.removeAllActions()
        characterNode.removeAllActions()
        character.xScale = 1
        character.yScale = 1
        let xPos = isAutoRunning ? character.position.x : homeX
        character.position = CGPoint(x: xPos, y: characterRestY)
        startJump()
    }

    private func performDoubleJump() {
        hasUsedDoubleJump = true
        let config = JumpPhysicsConfig(params: params, scaledHeight: scaledHeight())
        let currentY = character.position.y
        let restY = characterRestY
        let extraHeight = scaledHeight() * CGFloat(params.doubleJumpHeightFactor)
        let peakY = currentY + extraHeight

        character.removeAllActions()
        characterNode.removeAllActions()
        character.xScale = 1
        character.yScale = 1

        runDoubleJumpSequence(config: config, startY: currentY, restY: restY, peakY: peakY)
    }

    private func runJumpSequence(config: JumpPhysicsConfig, restY: CGFloat, peakY: CGFloat) {
        if showPlatforms {
            runPlatformSequence(config: config, restY: restY)
            return
        }
        updateFloatingTextCeiling(peakY: peakY)

        func setPhase(_ p: JumpPhase) -> SKAction {
            .run { [weak self] in self?.characterNode.setPhase(p) }
        }
        func scaleGroup(x: CGFloat, y: CGFloat, duration: TimeInterval) -> SKAction {
            .group([.scaleX(to: x, duration: duration), .scaleY(to: y, duration: duration)])
        }
        func moveTo(y: CGFloat, duration: TimeInterval, timing: SKActionTimingMode) -> SKAction {
            let a = SKAction.moveTo(y: y, duration: duration)
            a.timingMode = timing
            return a
        }

        let frameDur: TimeInterval = 2.0 / 60.0
        let ascentDuration  = params.ascentFrames / 60.0
        let descentDuration = params.descentFrames / 60.0

        var steps: [SKAction] = [
            // Squat anticipation
            spawnPhaseLabels(.squat),
            setPhase(.squat),
            scaleGroup(x: config.squatScaleX, y: config.squatScaleY, duration: config.squatDuration),

            // Launch stretch — briefly widen and elongate
            spawnPhaseLabels(.ascending),
            setPhase(.ascending),
            scaleGroup(x: config.launchScaleX, y: config.launchScaleY, duration: frameDur),

            // Rise to peak: position eases out (decelerates), scale relaxes back to neutral
            SKAction.group([
                moveTo(y: peakY, duration: ascentDuration, timing: .easeOut),
                scaleGroup(x: 1, y: 1, duration: ascentDuration * 0.4)
            ]),

            // Apex float
            spawnPhaseLabels(.apex),
            setPhase(.apex),
            .wait(forDuration: config.apexDuration),

            // Descent: position eases in (accelerates)
            spawnPhaseLabels(.descending),
            setPhase(.descending),
            moveTo(y: restY, duration: descentDuration, timing: .easeIn),

            // Land squash
            spawnPhaseLabels(.landing),
            setPhase(.landing),
            .run { [weak self] in self?.fireHaptic() },
            scaleGroup(x: config.landScaleX, y: config.landScaleY, duration: frameDur),

            // Recover to neutral
            scaleGroup(x: 1, y: 1, duration: config.landingDuration),
        ]

        // Rubber bounce: each bounce rises to 25% of the previous height.
        // Duration scales with sqrt(height ratio) = 0.5^i to match natural physics.
        // Squash on each landing is proportional to the bounce height ratio.
        if params.features.rubberBounce {
            let fullHeight = scaledHeight()
            let baseDeform = 1.0 - params.landScale  // how much the main landing deforms

            for i in 0..<Int(params.bounceCount) {
                let hr = CGFloat(pow(0.25, Double(i + 1)))  // 0.25, 0.0625, …
                let ds = Double(pow(0.5, Double(i + 1)))    // 0.5, 0.25, …  (sqrt of hr)
                let bounceY       = restY + fullHeight * hr
                let bAscent       = max(2.0 / 60.0, ascentDuration  * ds)
                let bDescent      = max(2.0 / 60.0, descentDuration * ds)
                let bLandingDur   = max(2.0 / 60.0, config.landingDuration * ds)
                let bSquashY      = CGFloat(1.0 - baseDeform * Double(hr))
                let bSquashX      = 1.0 / bSquashY

                steps += [
                    setPhase(.ascending),
                    moveTo(y: bounceY, duration: bAscent,  timing: .easeOut),
                    setPhase(.descending),
                    moveTo(y: restY,   duration: bDescent, timing: .easeIn),
                    setPhase(.landing),
                    .run { [weak self] in self?.fireHaptic() },
                    scaleGroup(x: bSquashX, y: bSquashY, duration: frameDur),
                    scaleGroup(x: 1,        y: 1,        duration: bLandingDur),
                ]
            }
        }

        steps += [
            // Idle and optionally loop
            setPhase(.idle),
            .run { [weak self] in
                guard let self else { return }
                self.isJumping = false
                if self.isLooping {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
                        self?.startJump()
                    }
                }
            }
        ]

        character.run(.sequence(steps), withKey: "jump")
    }

    // Platform sequence: Ground → P1 (38% height) → P2 (75% height) → Ground
    // Duration of each leg scales with sqrt(height ratio) to match natural physics.
    private func runPlatformSequence(config: JumpPhysicsConfig, restY: CGFloat) {
        func setPhase(_ p: JumpPhase) -> SKAction {
            .run { [weak self] in self?.characterNode.setPhase(p) }
        }
        func scaleGroup(x: CGFloat, y: CGFloat, duration: TimeInterval) -> SKAction {
            .group([.scaleX(to: x, duration: duration), .scaleY(to: y, duration: duration)])
        }
        func moveTo(y: CGFloat, duration: TimeInterval, timing: SKActionTimingMode) -> SKAction {
            let a = SKAction.moveTo(y: y, duration: duration)
            a.timingMode = timing
            return a
        }

        updatePlatformNodes()

        let frameDur: TimeInterval = 2.0 / 60.0
        let ascentDuration  = params.ascentFrames / 60.0
        let descentDuration = params.descentFrames / 60.0
        let fullH = scaledHeight()

        let p1Y = restY + fullH * 0.38
        let p2Y = restY + fullH * 0.75
        // The highest point of this sequence is standing on platform 2.
        updateFloatingTextCeiling(peakY: p2Y)

        let asc1  = max(frameDur, ascentDuration  * sqrt(0.38))  // ground → P1
        let asc2  = max(frameDur, ascentDuration  * sqrt(0.37))  // P1 → P2 (delta)
        let desc3 = max(frameDur, descentDuration * sqrt(0.75))  // P2 → ground

        func hop(to y: CGFloat, duration: TimeInterval) -> [SKAction] {
            [
                spawnPhaseLabels(.squat),
                setPhase(.squat),
                scaleGroup(x: config.squatScaleX, y: config.squatScaleY, duration: config.squatDuration),
                spawnPhaseLabels(.ascending),
                setPhase(.ascending),
                scaleGroup(x: config.launchScaleX, y: config.launchScaleY, duration: frameDur),
                SKAction.group([
                    moveTo(y: y, duration: duration, timing: .easeOut),
                    scaleGroup(x: 1, y: 1, duration: duration * 0.4)
                ]),
            ]
        }
        let land: [SKAction] = [
            spawnPhaseLabels(.landing),
            setPhase(.landing),
            .run { [weak self] in self?.fireHaptic() },
            scaleGroup(x: config.landScaleX, y: config.landScaleY, duration: frameDur),
            scaleGroup(x: 1, y: 1, duration: config.landingDuration),
        ]

        var steps: [SKAction] = []
        steps += hop(to: p1Y, duration: asc1) + land   // Leg 1: ground → platform 1
        steps += hop(to: p2Y, duration: asc2) + land   // Leg 2: platform 1 → platform 2
        steps += [                                     // Leg 3: platform 2 → ground
            spawnPhaseLabels(.descending),
            setPhase(.descending),
            moveTo(y: restY, duration: desc3, timing: .easeIn),
        ] + land
        steps += [
            setPhase(.idle),
            .run { [weak self] in
                guard let self else { return }
                self.isJumping = false
                self.hasUsedDoubleJump = false
                if self.isLooping {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
                        self?.startJump()
                    }
                }
            }
        ]

        character.run(.sequence(steps), withKey: "jump")
    }

    private func runDoubleJumpSequence(config: JumpPhysicsConfig, startY: CGFloat, restY: CGFloat, peakY: CGFloat) {
        updateFloatingTextCeiling(peakY: peakY)

        func setPhase(_ p: JumpPhase) -> SKAction {
            .run { [weak self] in self?.characterNode.setPhase(p) }
        }
        func scaleGroup(x: CGFloat, y: CGFloat, duration: TimeInterval) -> SKAction {
            .group([.scaleX(to: x, duration: duration), .scaleY(to: y, duration: duration)])
        }
        func moveTo(y: CGFloat, duration: TimeInterval, timing: SKActionTimingMode) -> SKAction {
            let a = SKAction.moveTo(y: y, duration: duration)
            a.timingMode = timing
            return a
        }

        let frameDur: TimeInterval = 2.0 / 60.0
        let fullHeight = scaledHeight()
        // Scale ascent duration by how far this jump actually travels vs. a ground jump
        let ascentDistance = max(peakY - startY, 0)
        let ascentFraction = fullHeight > 0 ? Double(ascentDistance / fullHeight) : 0
        let ascentDuration  = max(frameDur, params.ascentFrames / 60.0 * ascentFraction)
        let descentDuration = params.descentFrames / 60.0

        var steps: [SKAction] = [
            // Brief mid-air launch stretch (no squat — character is airborne)
            spawnPhaseLabels(.ascending),
            setPhase(.ascending),
            scaleGroup(x: config.launchScaleX, y: config.launchScaleY, duration: frameDur),

            // Rise to double-jump peak
            SKAction.group([
                moveTo(y: peakY, duration: ascentDuration, timing: .easeOut),
                scaleGroup(x: 1, y: 1, duration: ascentDuration * 0.4)
            ]),

            // Apex float
            spawnPhaseLabels(.apex),
            setPhase(.apex),
            .wait(forDuration: config.apexDuration),

            // Descent back to ground
            spawnPhaseLabels(.descending),
            setPhase(.descending),
            moveTo(y: restY, duration: descentDuration, timing: .easeIn),

            // Landing squash
            spawnPhaseLabels(.landing),
            setPhase(.landing),
            .run { [weak self] in self?.fireHaptic() },
            scaleGroup(x: config.landScaleX, y: config.landScaleY, duration: frameDur),
            scaleGroup(x: 1, y: 1, duration: config.landingDuration),
        ]

        if params.features.rubberBounce {
            let baseDeform = 1.0 - params.landScale
            let fullAscentDuration = params.ascentFrames / 60.0
            let fullDescentDuration = params.descentFrames / 60.0

            for i in 0..<Int(params.bounceCount) {
                let hr = CGFloat(pow(0.25, Double(i + 1)))
                let ds = Double(pow(0.5, Double(i + 1)))
                let bounceY = restY + fullHeight * hr
                let bAscent = max(frameDur, fullAscentDuration * ds)
                let bDescent = max(frameDur, fullDescentDuration * ds)
                let bLandingDur = max(frameDur, config.landingDuration * ds)
                let bSquashY = CGFloat(1.0 - baseDeform * Double(hr))
                let bSquashX = 1.0 / bSquashY

                steps += [
                    setPhase(.ascending),
                    moveTo(y: bounceY, duration: bAscent,  timing: .easeOut),
                    setPhase(.descending),
                    moveTo(y: restY,   duration: bDescent, timing: .easeIn),
                    setPhase(.landing),
                    .run { [weak self] in self?.fireHaptic() },
                    scaleGroup(x: bSquashX, y: bSquashY, duration: frameDur),
                    scaleGroup(x: 1,        y: 1,        duration: bLandingDur),
                ]
            }
        }

        steps += [
            setPhase(.idle),
            .run { [weak self] in
                guard let self else { return }
                self.isJumping = false
                self.hasUsedDoubleJump = false
                if self.isLooping {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
                        self?.startJump()
                    }
                }
            }
        ]

        character.run(.sequence(steps), withKey: "jump")
    }
}

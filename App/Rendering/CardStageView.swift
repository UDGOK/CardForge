import CardForgeCore
import SceneKit
import SwiftUI

/// Interactive 3D cards. Drag to turn, scroll or pinch to zoom, move the pointer to steer the light.
struct CardStageView: NSViewRepresentable {
    var items: [CardItem]
    var layout: StageLayout = .single
    var lighting = StageLighting()
    var textureWidth = 1536
    /// Set to true to flip the card over once.
    var showsBack = false
    var label: String
    var onReady: ((CardStage) -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeNSView(context: Context) -> StageNSView {
        let v = StageNSView()
        onReady?(v.stage)
        return v
    }

    func updateNSView(_ v: StageNSView, context: Context) {
        v.reduceMotion = reduceMotion
        v.setAccessibilityLabel(label)
        v.stage.apply(lighting)
        v.turn(toBack: showsBack)
        v.load(items.map { $0.key(width: textureWidth) }, layout: layout)
        v.wake()
    }

    static func dismantleNSView(_ v: StageNSView, coordinator: ()) { v.stop() }
}

@MainActor
final class StageNSView: SCNView {
    let stage = CardStage()
    var reduceMotion = false
    private var loaded: [ArtworkKey] = []
    private var loadedLayout: StageLayout?
    private var loader: Task<Void, Never>?
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var isBack = false
    private var dragVelocity = CGVector.zero

    init() {
        super.init(frame: .zero, options: nil)
        scene = stage.scene
        pointOfView = stage.camera
        backgroundColor = .clear
        antialiasingMode = .multisampling4X
        autoenablesDefaultLighting = false
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("Not used") }

    override var acceptsFirstResponder: Bool { true }

    func load(_ keys: [ArtworkKey], layout: StageLayout) {
        guard keys != loaded || layout != loadedLayout else { return }
        loaded = keys
        loadedLayout = layout
        loader?.cancel()
        loader = Task {
            var textures: [CardTextures] = []
            for k in keys {
                guard let t = await RenderService.shared.textures(k) else { return }
                textures.append(t)
            }
            guard !Task.isCancelled else { return }
            stage.show(textures, layout: layout)
            wake()
        }
    }

    func turn(toBack: Bool) {
        guard toBack != isBack else { return }
        isBack = toBack
        stage.yaw.target += toBack ? .pi : -.pi
    }

    // MARK: Animation

    /// Runs only while something is moving, so an idle window costs nothing.
    func wake() {
        if reduceMotion { stage.settle(); needsDisplay = true; return }
        guard link == nil, window != nil else { return }
        last = 0
        let l = displayLink(target: self, selector: #selector(tick(_:)))
        l.add(to: .main, forMode: .common)
        link = l
    }

    func stop() { link?.invalidate(); link = nil; loader?.cancel() }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { stop() } else { wake() }
    }

    @objc private func tick(_ l: CADisplayLink) {
        let dt = last == 0 ? 1.0 / 60 : l.timestamp - last
        last = l.timestamp
        stage.step(dt)
        if stage.isSettled { stage.settle(); link?.invalidate(); link = nil }
    }

    // MARK: Input

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    override func mouseMoved(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        stage.lightX.target = (p.x / max(bounds.width, 1) - 0.5) * 2
        stage.lightY.target = (p.y / max(bounds.height, 1) - 0.5) * 2
        wake()
    }

    override func mouseExited(with event: NSEvent) {
        stage.lightX.target = 0
        stage.lightY.target = 0
        wake()
    }

    override func mouseDown(with event: NSEvent) { window?.makeFirstResponder(self) }

    override func mouseDragged(with event: NSEvent) {
        turnBy(dx: event.deltaX * 0.009, dy: event.deltaY * 0.007)
    }

    override func mouseUp(with event: NSEvent) {
        if event.clickCount == 2 { reset() }
    }

    override func scrollWheel(with event: NSEvent) { zoom(1 - event.scrollingDeltaY * 0.004) }
    override func magnify(with event: NSEvent) { zoom(1 - event.magnification) }

    override func keyDown(with event: NSEvent) {
        switch event.specialKey {
        case .leftArrow: turnBy(dx: -0.25, dy: 0)
        case .rightArrow: turnBy(dx: 0.25, dy: 0)
        case .upArrow: turnBy(dx: 0, dy: -0.15)
        case .downArrow: turnBy(dx: 0, dy: 0.15)
        default: super.keyDown(with: event)
        }
    }

    private func turnBy(dx: Double, dy: Double) {
        stage.yaw.target += dx
        stage.pitch.target = min(max(stage.pitch.target + dy, -1.1), 1.1)
        wake()
    }

    private func zoom(_ k: Double) {
        guard let cam = stage.camera.camera else { return }
        cam.fieldOfView = min(max(cam.fieldOfView * k, 12), 44)
    }

    func reset() {
        let turns = (stage.yaw.target / (2 * .pi)).rounded() * 2 * .pi
        stage.yaw.target = turns + 0.32 + (isBack ? .pi : 0)
        stage.pitch.target = -0.10
        stage.camera.camera?.fieldOfView = 26
        wake()
    }
}

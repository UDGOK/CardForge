import CardForgeCore
import SceneKit

enum StageLayout: String, CaseIterable, Identifiable {
    case single, stack, compare
    var id: String { rawValue }
}

struct StageLighting: Equatable {
    var intensity: Double = 0.5
    var yaw: Double = 0
}

/// A damped spring. Stiffness and damping are per unit mass.
struct Spring {
    var value: Double
    var velocity = 0.0
    var target: Double
    var stiffness = 120.0
    var damping = 15.0

    init(_ v: Double) { value = v; target = v }

    mutating func step(_ dt: Double) {
        // Fixed substeps keep the motion stable when frames drop.
        var left = min(dt, 0.1)
        while left > 0 {
            let h = min(left, 1.0 / 240)
            velocity += ((target - value) * stiffness - velocity * damping) * h
            value += velocity * h
            left -= h
        }
    }

    var isSettled: Bool { abs(target - value) < 0.0004 && abs(velocity) < 0.0008 }

    mutating func settle() { value = target; velocity = 0 }
}

/// The 3D scene, independent of any view so it can also render to an image.
@MainActor
final class CardStage {
    let scene = SCNScene()
    let camera = SCNNode()
    private let pivot = SCNNode()
    private let key = SCNNode()
    /// A small lamp near the card. Its highlight falls off across the face, which is what makes brushed metal read as metal.
    private let lamp = SCNNode()
    private var cards: [SCNNode] = []

    private(set) var layout: StageLayout = .single
    var pitch = Spring(-0.10)
    var yaw = Spring(0.32)
    var lightX = Spring(0)
    var lightY = Spring(0)
    var spread = Spring(1)

    init() {
        let cam = SCNCamera()
        cam.fieldOfView = 26
        cam.wantsHDR = true
        cam.wantsExposureAdaptation = false
        cam.exposureOffset = 0
        cam.bloomIntensity = 0.25
        cam.bloomThreshold = 1.1
        cam.bloomBlurRadius = 12
        cam.zNear = 0.1
        cam.zFar = 40
        cam.screenSpaceAmbientOcclusionIntensity = 0.6
        cam.screenSpaceAmbientOcclusionRadius = 0.1
        camera.camera = cam
        camera.position = SCNVector3(0, 0, 3.4)
        scene.rootNode.addChildNode(camera)
        scene.rootNode.addChildNode(pivot)

        let light = SCNLight()
        light.type = .directional
        light.intensity = 700
        light.castsShadow = true
        light.shadowRadius = 9
        light.shadowSampleCount = 24
        light.shadowMapSize = CGSize(width: 2048, height: 2048)
        light.shadowColor = NSColor(white: 0, alpha: 0.7)
        light.orthographicScale = 3
        key.light = light
        scene.rootNode.addChildNode(key)
        let bulb = SCNLight()
        bulb.type = .omni
        bulb.color = NSColor(srgbRed: 1, green: 0.97, blue: 0.93, alpha: 1)
        lamp.light = bulb
        scene.rootNode.addChildNode(lamp)
        scene.lightingEnvironment.contents = StudioEnvironment.image
        scene.background.contents = NSColor.clear
        apply(StageLighting())
        pose()
    }

    func apply(_ l: StageLighting) {
        scene.lightingEnvironment.intensity = 0.5 + 1.5 * l.intensity
        scene.lightingEnvironment.contentsTransform = SCNMatrix4MakeRotation(CGFloat(l.yaw), 0, 1, 0)
        key.light?.intensity = 120 + 520 * l.intensity
        lamp.light?.intensity = 20 + 70 * l.intensity
    }

    /// Replaces the cards on stage, front card first.
    func show(_ textures: [CardTextures], layout: StageLayout) {
        let isNew = cards.count != textures.count || layout != self.layout
        self.layout = layout
        if isNew {
            cards.forEach { $0.removeFromParentNode() }
            cards = textures.map { _ in SCNNode(geometry: CardGeometryBuilder.make()) }
            cards.forEach(pivot.addChildNode)
            spread.value = 0.55
            spread.target = 1
        }
        for (node, t) in zip(cards, textures) { CardMaterials.apply(t, to: node.geometry!) }
        pose()
    }

    var isSettled: Bool { [pitch, yaw, lightX, lightY, spread].allSatisfy(\.isSettled) }

    func settle() {
        pitch.settle(); yaw.settle(); lightX.settle(); lightY.settle(); spread.settle()
        pose()
    }

    func step(_ dt: Double) {
        pitch.step(dt); yaw.step(dt); lightX.step(dt); lightY.step(dt); spread.step(dt)
        pose()
    }

    private func pose() {
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        // The pointer leans the card a little, so its reflections travel.
        pivot.eulerAngles = SCNVector3(pitch.value - lightY.value * 0.10, yaw.value + lightX.value * 0.14, 0)
        key.eulerAngles = SCNVector3(-0.75 + lightY.value * 0.5, -0.45 + lightX.value * 0.9, 0)
        lamp.position = SCNVector3(-0.62 + lightX.value * 1.1, 0.42 + lightY.value * 0.7, 0.95)
        let s = spread.value
        for (i, card) in cards.enumerated() {
            let d = Double(i)
            switch layout {
            case .single:
                card.position = SCNVector3Zero
                card.eulerAngles = SCNVector3Zero
            case .stack:
                let mid = Double(cards.count - 1) / 2
                card.position = SCNVector3(0, 0.05 + (d - mid) * 0.235 * s, -d * 0.16 * s)
                card.eulerAngles = SCNVector3(-0.32 * s, 0, 0)
            case .compare:
                card.position = SCNVector3((d - 0.5) * 1.72 * s, 0, 0)
                card.eulerAngles = SCNVector3(0, (0.5 - d) * 0.24 * s, 0)
            }
        }
        camera.position.z = layout == .compare ? 5.6 : layout == .stack ? 4.5 : 3.4
        SCNTransaction.commit()
    }

    /// Renders the stage as seen by the camera.
    func snapshot(size: CGSize) -> NSImage {
        let renderer = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
        renderer.scene = scene
        renderer.pointOfView = camera
        return renderer.snapshot(atTime: 0, with: size, antialiasingMode: .multisampling4X)
    }
}

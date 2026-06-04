import SceneKit
import SwiftUI
#if os(macOS)
import AppKit
#endif

struct ObstructionMapView: View {
    var map: StarBarObstructionMap

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                NativeSkyStageBackground()
                ObstructionDomeProjectionView(map: map)
            }
            .frame(height: 210)

            HStack(spacing: 14) {
                ObstructionLegendItem(label: "Unmapped", color: StarBarTheme.muted.opacity(0.78))
                ObstructionLegendItem(label: "Clear view", color: .white.opacity(0.92))
                ObstructionLegendItem(label: "Obstructions", color: Color(red: 0.92, green: 0.07, blue: 0.06))
                Spacer(minLength: 0)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("3D obstruction map")
        .accessibilityValue("\(formatNumber(map.obstructedPercent, digits: 1)) percent obstructed")
        .accessibilityHint("Drag to rotate the obstruction map.")
    }

    private var cardinalLabels: some View {
        GeometryReader { proxy in
            Group {
                Text("W")
                    .position(x: proxy.size.width * 0.57, y: proxy.size.height * 0.29)
                Text("N")
                    .position(x: proxy.size.width * 0.82, y: proxy.size.height * 0.50)
                Text("E")
                    .position(x: proxy.size.width * 0.48, y: proxy.size.height * 0.78)
                Text("S")
                    .position(x: proxy.size.width * 0.16, y: proxy.size.height * 0.53)
            }
            .font(.system(size: 9, weight: .semibold, design: .default))
            .monospacedDigit()
            .foregroundStyle(.white.opacity(0.78))
            .shadow(color: .black.opacity(0.8), radius: 3)
        }
        .allowsHitTesting(false)
    }
}

private struct ObstructionDomeProjectionView: View {
    var map: StarBarObstructionMap

    @State private var accumulatedPitch: Double = 0
    @State private var accumulatedYaw: Double = 0
    @GestureState private var dragOffset: CGSize = .zero

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { timeline in
            GeometryReader { proxy in
                let phase = timeline.date.timeIntervalSinceReferenceDate
                    .truncatingRemainder(dividingBy: 36) / 36
                let yaw = (phase * Double.pi * 2) + accumulatedYaw + (Double(dragOffset.width) / 110)
                let pitch = clampedPitch(accumulatedPitch + (Double(dragOffset.height) / 360))
                let sortedCells = projectedCells(in: proxy.size, yaw: yaw, pitch: pitch).sorted { $0.depth < $1.depth }
                let compass = CompassProjection(size: proxy.size, yaw: yaw)

                ZStack {
                    Canvas { context, _ in
                        drawGlow(in: &context, compass: compass)
                        drawCompass(in: &context, compass: compass)
                        for cell in sortedCells {
                            context.fill(
                                Path(ellipseIn: CGRect(
                                    x: cell.point.x - cell.radius,
                                    y: cell.point.y - cell.radius,
                                    width: cell.radius * 2,
                                    height: cell.radius * 2
                                )),
                                with: .color(cell.color)
                            )
                        }
                    }

                    Group {
                        Text("N").position(compass.cardinal("N"))
                        Text("E").position(compass.cardinal("E"))
                        Text("S").position(compass.cardinal("S"))
                        Text("W").position(compass.cardinal("W"))
                    }
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white.opacity(0.78))
                    .shadow(color: .black.opacity(0.85), radius: 3)

                    FauxStarlinkDishView()
                        .frame(width: 72, height: 54)
                        .rotationEffect(.degrees(-6 + (yaw * 180 / Double.pi / 12)))
                        .position(x: proxy.size.width * 0.52, y: proxy.size.height * 0.62)
                }
                .contentShape(Rectangle())
                .gesture(rotationGesture)
            }
        }
    }

    private var rotationGesture: some Gesture {
        DragGesture(minimumDistance: 1)
            .updating($dragOffset) { value, state, _ in
                state = value.translation
            }
            .onEnded { value in
                accumulatedYaw += Double(value.translation.width) / 110
                accumulatedPitch = clampedPitch(accumulatedPitch + (Double(value.translation.height) / 360))
            }
    }

    private func projectedCells(in size: CGSize, yaw: Double, pitch: Double) -> [ProjectedObstructionCell] {
        let center = CGPoint(x: size.width * 0.50, y: size.height * 0.58)
        let scale = min(size.width, size.height) * 0.62
        let cosYaw = cos(yaw)
        let sinYaw = sin(yaw)
        let cosPitch = cos(pitch)
        let sinPitch = sin(pitch)

        return map.cells.map { cell in
            let sourceX = cell.mapX
            let sourceY = cell.mapY
            let radius = min(max(sqrt((sourceX * sourceX) + (sourceY * sourceY)), 0), 1)
            let domeHeight = sqrt(max(0, 1 - (radius * radius)))
            let rotatedX = (sourceX * cosYaw) - (sourceY * sinYaw)
            let rotatedZ = (sourceX * sinYaw) + (sourceY * cosYaw)
            let pitchedHeight = (domeHeight * cosPitch) - (rotatedZ * sinPitch)
            let pitchedDepth = (rotatedZ * cosPitch) + (domeHeight * sinPitch)
            let depthScale = 0.82 + ((pitchedDepth + 1) * 0.09)
            let point = CGPoint(
                x: center.x + rotatedX * scale * 0.60 * depthScale,
                y: center.y + pitchedDepth * scale * 0.16 - pitchedHeight * scale * 0.45
            )
            let isObstruction = cell.severity >= 0.45
            let projectedRadius = (isObstruction ? 2.45 : 2.05) * depthScale

            return ProjectedObstructionCell(
                point: point,
                depth: pitchedDepth,
                radius: projectedRadius,
                color: color(for: cell.severity, depth: pitchedDepth)
            )
        }
    }

    private func clampedPitch(_ pitch: Double) -> Double {
        min(max(pitch, -0.42), 0.34)
    }

    private func color(for severity: Double, depth: Double) -> Color {
        let alpha = 0.68 + min(max((depth + 1) / 2, 0), 1) * 0.28
        switch severity {
        case ..<0:
            return Color(white: 0.22).opacity(alpha * 0.72)
        case 0.45...:
            return Color(red: 0.90, green: 0.02, blue: 0.03).opacity(alpha)
        case 0.22..<0.45:
            return Color(red: 0.70, green: 0.02, blue: 0.04).opacity(alpha * 0.9)
        default:
            return Color.white.opacity(alpha * 0.84)
        }
    }

    private func drawGlow(in context: inout GraphicsContext, compass: CompassProjection) {
        let glowRect = CGRect(
            x: compass.center.x - compass.radiusX * 0.65,
            y: compass.center.y - compass.radiusY * 0.72,
            width: compass.radiusX * 1.3,
            height: compass.radiusY * 1.44
        )
        context.fill(Path(ellipseIn: glowRect), with: .color(.white.opacity(0.09)))
    }

    private func drawCompass(in context: inout GraphicsContext, compass: CompassProjection) {
        for index in 0..<128 {
            guard index % 2 == 0 || index % 5 == 0 else {
                continue
            }
            let angle = Double(index) / 128 * Double.pi * 2
            let point = CGPoint(
                x: compass.center.x + cos(angle) * compass.radiusX,
                y: compass.center.y + sin(angle) * compass.radiusY
            )
            let dot = CGRect(x: point.x - 1, y: point.y - 1, width: 2, height: 2)
            context.fill(Path(ellipseIn: dot), with: .color(.white.opacity(0.42)))
        }
    }
}

private struct ProjectedObstructionCell {
    var point: CGPoint
    var depth: Double
    var radius: Double
    var color: Color
}

private struct CompassProjection {
    var center: CGPoint
    var radiusX: CGFloat
    var radiusY: CGFloat
    var yaw: Double

    init(size: CGSize, yaw: Double) {
        center = CGPoint(x: size.width * 0.50, y: size.height * 0.72)
        radiusX = size.width * 0.30
        radiusY = size.height * 0.11
        self.yaw = yaw
    }

    func cardinal(_ label: String) -> CGPoint {
        let coordinate: CGPoint
        switch label {
        case "N":
            coordinate = CGPoint(x: 0, y: -1)
        case "E":
            coordinate = CGPoint(x: 1, y: 0)
        case "S":
            coordinate = CGPoint(x: 0, y: 1)
        default:
            coordinate = CGPoint(x: -1, y: 0)
        }

        let rotatedX = (Double(coordinate.x) * cos(yaw)) - (Double(coordinate.y) * sin(yaw))
        let rotatedY = (Double(coordinate.x) * sin(yaw)) + (Double(coordinate.y) * cos(yaw))
        return CGPoint(
            x: center.x + CGFloat(rotatedX) * radiusX * 1.13,
            y: center.y + CGFloat(rotatedY) * radiusY * 1.35
        )
    }
}

#if os(macOS)
private struct ObstructionDomeSceneView: NSViewRepresentable {
    var map: StarBarObstructionMap

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero)
        view.backgroundColor = .clear
        view.allowsCameraControl = true
        view.autoenablesDefaultLighting = false
        view.antialiasingMode = .multisampling4X
        view.rendersContinuously = false
        view.scene = context.coordinator.scene(for: map)
        return view
    }

    func updateNSView(_ view: SCNView, context: Context) {
        view.scene = context.coordinator.scene(for: map)
    }

    final class Coordinator {
        private var cachedSignature = ""
        private var cachedScene: SCNScene?

        func scene(for map: StarBarObstructionMap) -> SCNScene {
            let signature = "\(map.cells.count)-\(Int(map.obstructedPercent * 100))-\(Int(map.coveragePercent * 100))"
            if cachedSignature == signature, let cachedScene {
                return cachedScene
            }

            let scene = SCNScene()
            scene.background.contents = NSColor.clear

            let root = scene.rootNode
            root.addChildNode(cameraNode())
            root.addChildNode(lightNode())
            root.addChildNode(compassNode())
            root.addChildNode(dishNode())
            root.addChildNode(pointCloudNode(for: map))

            cachedSignature = signature
            cachedScene = scene
            return scene
        }

        private func cameraNode() -> SCNNode {
            let camera = SCNCamera()
            camera.usesOrthographicProjection = true
            camera.orthographicScale = 2.55
            camera.zNear = 0.01
            camera.zFar = 100

            let node = SCNNode()
            node.camera = camera
            node.position = SCNVector3(0.08, 0.82, 2.85)
            node.look(at: SCNVector3(0, 0.36, 0))
            return node
        }

        private func lightNode() -> SCNNode {
            let light = SCNLight()
            light.type = .ambient
            light.intensity = 850
            light.color = NSColor.white

            let node = SCNNode()
            node.light = light
            return node
        }

        private func compassNode() -> SCNNode {
            let node = SCNNode()
            let dotGeometry = SCNSphere(radius: 0.008)
            dotGeometry.segmentCount = 5
            dotGeometry.firstMaterial = material(color: NSColor.white.withAlphaComponent(0.34))

            for index in 0..<118 {
                guard index % 3 != 1 else {
                    continue
                }

                let angle = Double(index) / 118 * Double.pi * 2
                let dot = SCNNode(geometry: dotGeometry)
                dot.position = SCNVector3(
                    Float(cos(angle) * 1.12),
                    0.014,
                    Float(sin(angle) * 0.72)
                )
                node.addChildNode(dot)
            }

            for radius in [0.42, 0.72] {
                let ringGeometry = SCNSphere(radius: 0.005)
                ringGeometry.segmentCount = 5
                ringGeometry.firstMaterial = material(color: NSColor.white.withAlphaComponent(0.12))
                for index in stride(from: 0, to: 96, by: 4) {
                    let angle = Double(index) / 96 * Double.pi * 2
                    let dot = SCNNode(geometry: ringGeometry)
                    dot.position = SCNVector3(
                        Float(cos(angle) * radius),
                        0.01,
                        Float(sin(angle) * radius * 0.64)
                    )
                    node.addChildNode(dot)
                }
            }

            return node
        }

        private func dishNode() -> SCNNode {
            let parent = SCNNode()

            let shadow = SCNNode(geometry: SCNCylinder(radius: 0.42, height: 0.004))
            shadow.geometry?.firstMaterial = material(color: NSColor.black.withAlphaComponent(0.55))
            shadow.scale = SCNVector3(1.25, 1, 0.34)
            shadow.position = SCNVector3(0.02, 0.012, 0.02)
            parent.addChildNode(shadow)

            let plate = SCNNode(geometry: SCNBox(width: 0.42, height: 0.035, length: 0.29, chamferRadius: 0.015))
            let plateMaterial = SCNMaterial()
            plateMaterial.diffuse.contents = NSColor(white: 0.9, alpha: 1)
            plateMaterial.emission.contents = NSColor(white: 0.18, alpha: 1)
            plateMaterial.specular.contents = NSColor.white.withAlphaComponent(0.7)
            plate.geometry?.firstMaterial = plateMaterial
            plate.position = SCNVector3(0, 0.075, 0)
            plate.eulerAngles = SCNVector3(-0.22, 0.0, 0.34)
            parent.addChildNode(plate)

            let support = SCNNode(geometry: SCNCylinder(radius: 0.018, height: 0.22))
            support.geometry?.firstMaterial = material(color: NSColor(white: 0.72, alpha: 1))
            support.position = SCNVector3(-0.06, 0.035, 0.07)
            support.eulerAngles = SCNVector3(0.82, 0, -0.4)
            parent.addChildNode(support)

            return parent
        }

        private func pointCloudNode(for map: StarBarObstructionMap) -> SCNNode {
            let parent = SCNNode()
            let unmappedGeometry = pointGeometry(color: NSColor(white: 0.45, alpha: 0.72), radius: 0.011)
            let clearGeometry = pointGeometry(color: NSColor(white: 0.92, alpha: 0.95), radius: 0.012)
            let softObstructionGeometry = pointGeometry(color: NSColor(red: 0.72, green: 0.02, blue: 0.04, alpha: 0.92), radius: 0.012)
            let obstructionGeometry = pointGeometry(color: NSColor(red: 1.0, green: 0.0, blue: 0.05, alpha: 1), radius: 0.014)

            for cell in map.cells {
                let geometry: SCNGeometry
                switch cell.severity {
                case ..<0:
                    geometry = unmappedGeometry
                case 0.45...:
                    geometry = obstructionGeometry
                case 0.22..<0.45:
                    geometry = softObstructionGeometry
                default:
                    geometry = clearGeometry
                }

                let point = SCNNode(geometry: geometry)
                point.position = domePosition(for: cell)
                parent.addChildNode(point)
            }

            return parent
        }

        private func domePosition(for cell: StarBarObstructionCell) -> SCNVector3 {
            let maxThetaDegrees = 80.0
            let fallbackRadius = min(max((90 - cell.elevation) / maxThetaDegrees, 0), 1)
            let azimuth = cell.azimuth * .pi / 180
            let normalizedX = (abs(cell.mapX) > 0.0001 || abs(cell.mapY) > 0.0001)
                ? cell.mapX
                : sin(azimuth) * fallbackRadius
            let normalizedY = (abs(cell.mapX) > 0.0001 || abs(cell.mapY) > 0.0001)
                ? cell.mapY
                : -cos(azimuth) * fallbackRadius
            let radialDistance = min(max(sqrt(normalizedX * normalizedX + normalizedY * normalizedY), 0), 1)
            let theta = radialDistance * maxThetaDegrees * .pi / 180
            let horizonCos = cos(maxThetaDegrees * .pi / 180)
            let height = (cos(theta) - horizonCos) / (1 - horizonCos)

            return SCNVector3(
                Float(normalizedX * 1.02),
                Float(height * 1.03 + 0.12),
                Float(normalizedY * 1.02)
            )
        }

        private func pointGeometry(color: NSColor, radius: CGFloat) -> SCNSphere {
            let geometry = SCNSphere(radius: radius)
            geometry.segmentCount = 6
            geometry.firstMaterial = material(color: color)
            return geometry
        }

        private func material(color: NSColor) -> SCNMaterial {
            let material = SCNMaterial()
            material.diffuse.contents = color
            material.emission.contents = color.withAlphaComponent(min(color.alphaComponent + 0.15, 1))
            material.lightingModel = .constant
            material.isDoubleSided = true
            return material
        }
    }
}
#endif

private struct ObstructionLegendItem: View {
    var label: String
    var color: Color

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            Text(label)
                .font(StarBarTypography.tinyValue)
                .foregroundStyle(StarBarTheme.secondaryText)
        }
    }
}

#Preview {
    ObstructionMapView(map: .sample)
        .padding()
        .frame(width: 360)
        .background(StarBarTheme.background)
        .preferredColorScheme(.dark)
}

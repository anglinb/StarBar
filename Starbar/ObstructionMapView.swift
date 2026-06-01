import SceneKit
import SwiftUI

struct ObstructionMapView: View {
    var map: StarbarObstructionMap

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(
                        RadialGradient(
                            colors: [
                                Color.white.opacity(0.14),
                                Color(red: 0.02, green: 0.05, blue: 0.04),
                                Color.black.opacity(0.96)
                            ],
                            center: .center,
                            startRadius: 12,
                            endRadius: 190
                        )
                    )

                ObstructionDomeSceneView(map: map)
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                cardinalLabels
            }
            .aspectRatio(0.95, contentMode: .fit)
            .frame(minHeight: 400)

            HStack(spacing: 14) {
                ObstructionLegendItem(label: "Unmapped", color: StarbarTheme.muted.opacity(0.78))
                ObstructionLegendItem(label: "Clear view", color: .white.opacity(0.92))
                ObstructionLegendItem(label: "Obstructions", color: StarbarTheme.danger)
                Spacer(minLength: 0)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("3D obstruction map")
        .accessibilityValue("\(formatNumber(map.obstructedPercent, digits: 1)) percent obstructed")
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

private struct ObstructionDomeSceneView: NSViewRepresentable {
    var map: StarbarObstructionMap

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

        func scene(for map: StarbarObstructionMap) -> SCNScene {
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

        private func pointCloudNode(for map: StarbarObstructionMap) -> SCNNode {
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

        private func domePosition(for cell: StarbarObstructionCell) -> SCNVector3 {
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

private struct ObstructionLegendItem: View {
    var label: String
    var color: Color

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            Text(label)
                .font(StarbarTypography.tinyValue)
                .foregroundStyle(StarbarTheme.secondaryText)
        }
    }
}

#Preview {
    ObstructionMapView(map: .sample)
        .padding()
        .frame(width: 360)
        .background(StarbarTheme.background)
        .preferredColorScheme(.dark)
}

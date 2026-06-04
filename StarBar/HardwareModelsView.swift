import SwiftUI
import WebKit
#if canImport(UIKit)
import UIKit
#endif

#if os(macOS)
typealias PlatformWebViewRepresentable = NSViewRepresentable
#else
typealias PlatformWebViewRepresentable = UIViewRepresentable
#endif

struct HardwareModelsScreen: View {
    var snapshot: StarlinkSnapshot

    @State private var selectedModel: StarlinkHardwareModel
    @State private var sceneMode: HardwareSceneMode = .status

    init(snapshot: StarlinkSnapshot) {
        self.snapshot = snapshot
        _selectedModel = State(initialValue: StarlinkHardwareModel.bestDishMatch(for: snapshot))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HardwareModelViewer(
                snapshot: snapshot,
                selectedModel: selectedModel,
                sceneMode: sceneMode
            )
            .frame(height: 310)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(StarBarTheme.border, lineWidth: 1)
            )

            Picker("Scene", selection: $sceneMode) {
                ForEach(HardwareSceneMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            if sceneMode == .inspect {
                Picker("Hardware", selection: $selectedModel) {
                    ForEach(StarlinkHardwareModel.allCases) { model in
                        Text(model.title).tag(model)
                    }
                }
                .pickerStyle(.menu)
            }

            SectionBlock(title: "Detected") {
                HardwareFactRow(label: "Dish", value: snapshot.dishDeviceInfo?.hardwareVersion ?? snapshot.dishStatus?.hardwareVersion ?? "Unknown")
                HardwareFactRow(label: "Router", value: snapshot.routerDeviceInfo?.hardwareVersion ?? snapshot.routerStatus?.hardwareVersion ?? "Unknown")
                HardwareFactRow(label: "Models", value: "\(StarlinkHardwareModel.bestDishMatch(for: snapshot).title) + \(StarlinkHardwareModel.bestRouterMatch(for: snapshot).title)")
            }
        }
    }
}

enum StarlinkHardwareModel: String, CaseIterable, Identifiable {
    case dishMini = "dish_mini.glb"
    case dishMiniStickerless = "dish_mini_stickerless.glb"
    case dishStandardV4 = "dish_v4.glb"
    case dishStandardV3 = "dish_v3.glb"
    case dishStandardV2 = "dish_v2.glb"
    case dishHighPerformance = "dish_hp.glb"
    case dishHighPerformanceFlat = "dish_hp_flat.glb"
    case dishHighPerformanceV4 = "dish_hpv4.glb"
    case routerGen1 = "router_gen1.glb"
    case routerGen2 = "router_gen2.glb"
    case routerGen3 = "router_gen3.glb"
    case routerMini = "router_mini1.glb"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dishMini: "Mini"
        case .dishMiniStickerless: "Mini, stickerless"
        case .dishStandardV4: "Standard Gen 3"
        case .dishStandardV3: "Standard Gen 2"
        case .dishStandardV2: "Standard actuated"
        case .dishHighPerformance: "High Performance"
        case .dishHighPerformanceFlat: "Flat High Performance"
        case .dishHighPerformanceV4: "Performance Gen 3"
        case .routerGen1: "Router Gen 1"
        case .routerGen2: "Router Gen 2"
        case .routerGen3: "Router Gen 3"
        case .routerMini: "Router Gen 4 / Mini"
        }
    }

    var isRouter: Bool {
        rawValue.hasPrefix("router")
    }

    var isDish: Bool {
        rawValue.hasPrefix("dish")
    }

    static func bestDishMatch(for snapshot: StarlinkSnapshot) -> StarlinkHardwareModel {
        let hardware = (snapshot.dishDeviceInfo?.hardwareVersion ?? snapshot.dishStatus?.hardwareVersion ?? "").lowercased()
        let guestDish = (snapshot.routerGuestInfo?.dishHardwareVersion ?? "").lowercased()
        let combined = "\(hardware) \(guestDish)"

        if combined.contains("mini") {
            return .dishMiniStickerless
        }
        if combined.contains("hpv4") || (combined.contains("hp") && combined.contains("v4")) {
            return .dishHighPerformanceV4
        }
        if combined.contains("flat") || combined.contains("high_performance") || combined.contains("high-performance") {
            return .dishHighPerformanceFlat
        }
        if combined.contains("hp") || combined.contains("performance") {
            return .dishHighPerformance
        }
        if combined.contains("v2") || combined.contains("rev2") || combined.contains("dishy") {
            return .dishStandardV2
        }
        if combined.contains("v3") || combined.contains("gen2") {
            return .dishStandardV3
        }
        return .dishStandardV4
    }

    static func bestRouterMatch(for snapshot: StarlinkSnapshot) -> StarlinkHardwareModel {
        let hardware = (snapshot.routerDeviceInfo?.hardwareVersion ?? snapshot.routerStatus?.hardwareVersion ?? "").lowercased()
        let index = (snapshot.routerDeviceInfo?.hardwareIndex ?? snapshot.routerGuestInfo?.routerHardwareVersion ?? "").lowercased()
        let combined = "\(hardware) \(index)"

        if combined.contains("mini") || combined.contains("v4") || combined.contains("gen4") || combined.contains("cohoused") {
            return .routerMini
        }
        if combined.contains("v3") || combined.contains("gen3") {
            return .routerGen3
        }
        if combined.contains("v2") || combined.contains("gen2") {
            return .routerGen2
        }
        return .routerGen1
    }
}

enum HardwareSceneMode: String, CaseIterable, Identifiable {
    case status
    case alignment
    case setup
    case inspect

    var id: String { rawValue }

    var title: String {
        switch self {
        case .status: "Status"
        case .alignment: "Align"
        case .setup: "Setup"
        case .inspect: "Inspect"
        }
    }
}

struct HardwareModelViewer: PlatformWebViewRepresentable {
    var snapshot: StarlinkSnapshot
    var selectedModel: StarlinkHardwareModel
    var sceneMode: HardwareSceneMode

    #if os(macOS)
    func makeNSView(context: Context) -> WKWebView {
        makeWebView(context: context)
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        updateWebView(webView, context: context)
    }
    #else
    func makeUIView(context: Context) -> WKWebView {
        makeWebView(context: context)
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        updateWebView(webView, context: context)
    }
    #endif

    private func makeWebView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.preferences.setValue(true, forKey: "allowFileAccessFromFileURLs")

        let webView = WKWebView(frame: .zero, configuration: configuration)
        #if os(macOS)
        webView.setValue(false, forKey: "drawsBackground")
        #else
        webView.isOpaque = false
        webView.backgroundColor = .clear
        webView.scrollView.backgroundColor = .clear
        #endif
        webView.navigationDelegate = context.coordinator
        webView.loadHTMLString(html, baseURL: Self.modelsDirectory)
        return webView
    }

    private func updateWebView(_ webView: WKWebView, context: Context) {
        let signature = [
            selectedModel.rawValue,
            sceneMode.rawValue,
            StarlinkHardwareModel.bestDishMatch(for: snapshot).rawValue,
            StarlinkHardwareModel.bestRouterMatch(for: snapshot).rawValue,
            "\(tiltDegrees)",
            "\(azimuthDegrees)",
            "\(isCohoused)"
        ].joined(separator: "|")
        guard context.coordinator.signature != signature else {
            return
        }
        context.coordinator.signature = signature
        webView.loadHTMLString(html, baseURL: Self.modelsDirectory)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var signature = ""
    }

    private static var modelsDirectory: URL {
        let fileManager = FileManager.default
        if let resourceURL = Bundle.main.resourceURL {
            let nestedURL = resourceURL.appendingPathComponent("HardwareModels", isDirectory: true)
            if fileManager.fileExists(atPath: nestedURL.appendingPathComponent("three.module.js").path) {
                return nestedURL
            }
            if fileManager.fileExists(atPath: resourceURL.appendingPathComponent("three.module.js").path) {
                return resourceURL
            }
        }
        return URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("HardwareModels", isDirectory: true)
    }

    private var dishModel: StarlinkHardwareModel {
        StarlinkHardwareModel.bestDishMatch(for: snapshot)
    }

    private var routerModel: StarlinkHardwareModel {
        StarlinkHardwareModel.bestRouterMatch(for: snapshot)
    }

    private var tiltDegrees: Double {
        guard let elevation = snapshot.dishStatus?.boresightElevationDeg else {
            return dishModel == .dishStandardV2 ? 25 : 0
        }
        return max(-15, min(70, 90 - elevation))
    }

    private var azimuthDegrees: Double {
        snapshot.dishStatus?.boresightAzimuthDeg ?? 0
    }

    private var isCohoused: Bool {
        snapshot.routerDeviceInfo?.dishCohoused == true
            || snapshot.routerGuestInfo?.isGuest == true
            || (snapshot.routerDeviceInfo?.hardwareIndex ?? "").localizedCaseInsensitiveContains("cohoused")
            || routerModel == .routerMini
    }

    private var html: String {
        let mode = sceneMode.rawValue
        let standaloneFile = selectedModel.rawValue
        let standaloneIsRouter = selectedModel.isRouter ? "true" : "false"
        let routerVisible = (!isCohoused && sceneMode != .alignment) ? "true" : "false"
        let pulse = snapshot.health == .healthy ? "true" : "false"
        let dim = snapshot.health == .offline || snapshot.health == .unavailable ? "true" : "false"

        return """
        <!doctype html>
        <html>
        <head>
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>
        html, body, #stage {
          margin: 0;
          width: 100%;
          height: 100%;
          overflow: hidden;
          background: #000;
        }
        #status {
          position: fixed;
          inset: auto 12px 10px 12px;
          color: rgba(255,255,255,.58);
          font: 12px -apple-system, BlinkMacSystemFont, sans-serif;
          pointer-events: none;
        }
        </style>
        </head>
        <body>
        <div id="stage"></div>
        <div id="status"></div>
        <script type="module">
        import * as THREE from "./three.module.js";
        import { GLTFLoader } from "./GLTFLoader.js";

        const config = {
          mode: "\(mode)",
          dishFile: "\(dishModel.rawValue)",
          routerFile: "\(routerModel.rawValue)",
          standaloneFile: "\(standaloneFile)",
          standaloneIsRouter: \(standaloneIsRouter),
          routerVisible: \(routerVisible),
          dishTiltDeg: \(tiltDegrees),
          dishAzimuthDeg: \(azimuthDegrees),
          dim: \(dim),
          pulse: \(pulse)
        };

        const stage = document.getElementById("stage");
        const status = document.getElementById("status");
        const scene = new THREE.Scene();
        const camera = new THREE.PerspectiveCamera(34, 1, 0.01, 100);
        const renderer = new THREE.WebGLRenderer({ antialias: true, alpha: true });
        const loader = new GLTFLoader();
        const rig = new THREE.Group();
        const clock = new THREE.Clock();
        const loaded = [];
        let cable = null;
        let pulseDot = null;
        let scanRing = null;

        renderer.setClearColor(0x000000, 1);
        renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
        stage.appendChild(renderer.domElement);

        scene.add(rig);
        scene.add(new THREE.HemisphereLight(0xffffff, 0x171717, 2.1));

        const key = new THREE.DirectionalLight(0xffffff, 3.2);
        key.position.set(2.5, 3.4, 4.5);
        scene.add(key);

        const rim = new THREE.DirectionalLight(0x93b6ff, 1.4);
        rim.position.set(-3.2, 1.6, -2.2);
        scene.add(rim);

        camera.position.set(0, 0.55, 4.55);
        camera.lookAt(0, 0, 0);
        createFloor();
        buildScene();

        async function buildScene() {
          try {
            if (config.mode === "inspect") {
              const model = await loadModel(config.standaloneFile, config.standaloneIsRouter ? 1.35 : 1.8);
              model.position.set(0, -0.02, 0);
              rig.add(model);
              loaded.push(model);
            } else {
              const dish = await loadModel(config.dishFile, 1.45);
              dish.position.set(config.routerVisible ? -0.7 : 0, 0, 0);
              dish.rotation.y = THREE.MathUtils.degToRad(config.dishAzimuthDeg);
              applyDishTilt(dish, config.dishTiltDeg);
              rig.add(dish);
              loaded.push(dish);

              if (config.routerVisible) {
                const router = await loadModel(config.routerFile, 0.7);
                router.position.set(0.95, -0.18, 0.02);
                router.rotation.y = -0.35;
                rig.add(router);
                loaded.push(router);
                createCable(dish.position, router.position);
              }
            }

            if (config.mode === "alignment") {
              createScanRing();
            }
            if (config.mode === "setup") {
              createSetupWires();
            }

            status.textContent = "";
            requestAnimationFrame(tick);
          } catch (error) {
            status.textContent = "Unable to load Starlink hardware";
            console.error(error);
          }
        }

        function loadModel(file, targetSize) {
          return new Promise((resolve, reject) => {
            loader.load(file, (gltf) => {
              const object = gltf.scene.clone(true);
              normalize(object, targetSize);
              applyMaterials(object);
              resolve(object);
            }, undefined, reject);
          });
        }

        function normalize(object, targetSize) {
          const box = new THREE.Box3().setFromObject(object);
          const size = box.getSize(new THREE.Vector3());
          const center = box.getCenter(new THREE.Vector3());
          const maxSide = Math.max(size.x, size.y, size.z) || 1;
          object.position.sub(center);
          object.scale.setScalar(targetSize / maxSide);
        }

        function applyMaterials(object) {
          object.traverse((node) => {
            if (!node.material) return;
            const materials = Array.isArray(node.material) ? node.material : [node.material];
            for (const material of materials) {
              material.transparent = material.transparent || config.dim;
              material.opacity = config.dim ? Math.min(material.opacity ?? 1, 0.42) : (material.opacity ?? 1);
              material.metalness = Math.min(material.metalness ?? 0.2, 0.38);
              material.roughness = Math.max(material.roughness ?? 0.55, 0.42);
              if (material.name && material.name.toLowerCase().includes("light")) {
                material.emissive = new THREE.Color(config.pulse ? 0x66ffcc : 0x333333);
                material.emissiveIntensity = config.pulse ? 1.6 : 0.25;
              }
            }
          });
        }

        function applyDishTilt(object, tiltDeg) {
          const tiltNode = object.getObjectByName("Tilt");
          const target = tiltNode || object;
          if (tiltNode || config.mode === "alignment") {
            target.rotation.x = THREE.MathUtils.degToRad(tiltDeg);
          }
        }

        function createFloor() {
          const floor = new THREE.Mesh(
            new THREE.CircleGeometry(1.82, 96),
            new THREE.MeshBasicMaterial({ color: 0xffffff, transparent: true, opacity: 0.052 })
          );
          floor.rotation.x = -Math.PI / 2;
          floor.position.y = -0.74;
          scene.add(floor);

          const ring = new THREE.Mesh(
            new THREE.RingGeometry(1.52, 1.55, 96),
            new THREE.MeshBasicMaterial({ color: 0xffffff, transparent: true, opacity: 0.16 })
          );
          ring.rotation.x = -Math.PI / 2;
          ring.position.y = -0.735;
          scene.add(ring);
        }

        function createCable(from, to) {
          const points = [
            new THREE.Vector3(from.x + 0.28, -0.52, 0),
            new THREE.Vector3((from.x + to.x) / 2, -0.67, 0),
            new THREE.Vector3(to.x - 0.18, -0.52, 0)
          ];
          cable = new THREE.Line(
            new THREE.BufferGeometry().setFromPoints(points),
            new THREE.LineBasicMaterial({ color: 0xffffff, transparent: true, opacity: config.dim ? 0.16 : 0.36 })
          );
          rig.add(cable);

          pulseDot = new THREE.Mesh(
            new THREE.SphereGeometry(0.025, 16, 8),
            new THREE.MeshBasicMaterial({ color: 0xffffff, transparent: true, opacity: 0.86 })
          );
          rig.add(pulseDot);
        }

        function createScanRing() {
          scanRing = new THREE.Mesh(
            new THREE.TorusGeometry(1.16, 0.006, 8, 96),
            new THREE.MeshBasicMaterial({ color: 0x9fd8ff, transparent: true, opacity: 0.34 })
          );
          scanRing.rotation.x = Math.PI / 2;
          scanRing.position.y = 0.06;
          rig.add(scanRing);
        }

        function createSetupWires() {
          const material = new THREE.LineBasicMaterial({ color: 0xffffff, transparent: true, opacity: 0.42 });
          for (const y of [-0.06, -0.18]) {
            const wire = new THREE.Line(
              new THREE.BufferGeometry().setFromPoints([
                new THREE.Vector3(-1.1, y, -0.22),
                new THREE.Vector3(1.12, y - 0.08, -0.22)
              ]),
              material
            );
            rig.add(wire);
          }
        }

        function resize() {
          const rect = stage.getBoundingClientRect();
          const width = Math.max(1, rect.width);
          const height = Math.max(1, rect.height);
          camera.aspect = width / height;
          camera.updateProjectionMatrix();
          renderer.setSize(width, height, false);
        }

        new ResizeObserver(resize).observe(stage);
        resize();

        function tick() {
          const elapsed = clock.getElapsedTime();
          const reveal = Math.min(1, elapsed / 0.9);
          const ease = 1 - Math.pow(1 - reveal, 3);

          rig.scale.setScalar(0.9 + ease * 0.1);
          rig.position.y = Math.sin(elapsed * 1.15) * 0.018;

          if (config.mode === "status") {
            rig.rotation.y = Math.sin(elapsed * 0.22) * 0.18;
          } else if (config.mode === "alignment") {
            rig.rotation.y = Math.sin(elapsed * 0.55) * 0.34;
            if (scanRing) {
              scanRing.rotation.z = elapsed * 0.9;
              scanRing.material.opacity = 0.22 + Math.sin(elapsed * 1.8) * 0.08;
            }
          } else if (config.mode === "setup") {
            rig.rotation.y = -0.45 + ease * 0.38 + Math.sin(elapsed * 0.28) * 0.04;
          } else {
            rig.rotation.y = elapsed * 0.24;
            rig.rotation.x = -0.08 + Math.sin(elapsed * 0.6) * 0.04;
          }

          if (pulseDot && cable) {
            const t = (elapsed * 0.45) % 1;
            const positions = cable.geometry.attributes.position;
            const p0 = new THREE.Vector3().fromBufferAttribute(positions, 0);
            const p2 = new THREE.Vector3().fromBufferAttribute(positions, 2);
            pulseDot.position.lerpVectors(p0, p2, t);
            pulseDot.material.opacity = config.pulse ? 0.42 + Math.sin(elapsed * 5) * 0.2 : 0.15;
          }

          renderer.render(scene, camera);
          requestAnimationFrame(tick);
        }
        </script>
        </body>
        </html>
        """
    }
}

private struct HardwareFactRow: View {
    var label: String
    var value: String

    var body: some View {
        HStack(spacing: 12) {
            Text(label)
                .font(StarBarTypography.tinyLabel)
                .foregroundStyle(StarBarTheme.muted)
                .frame(width: 52, alignment: .leading)
            Text(value)
                .font(StarBarTypography.tinyValue)
                .foregroundStyle(StarBarTheme.primaryText)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(StarBarTheme.surface)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

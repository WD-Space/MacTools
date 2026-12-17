import Foundation

/// UI 自验用的轻量场景桥。
///
/// 为什么不用 mactool:// URL：SwiftUI 的 `WindowGroup` 每收到一个外部 URL
/// 都会新建一个窗口（表现为窗口顶部标签越点越多）。这里让验证脚本写一个
/// 小的 JSON 控制文件，App 读取后切换现有窗口的场景 / 离屏出图，
/// 既不开新窗口，也不依赖「自动化」或「屏幕录制」TCC 授权。
///
/// 只在控制文件存在时才有实际工作，Timer 每 0.4s 做一次文件读取，开销可忽略。
@MainActor
final class SceneBridge {
    static let shared = SceneBridge()

    private let controlFile = URL(fileURLWithPath: "/tmp/mactools-scene.json")
    private var timer: Timer?
    private var lastNonce: String = ""

    private init() {}

    func start() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
    }

    private func poll() {
        guard let data = try? Data(contentsOf: controlFile),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let scene = obj["scene"] as? String,
              let nonce = obj["nonce"] as? String,
              nonce != lastNonce else { return }
        lastNonce = nonce
        guard let item = ShotRenderer.selection(for: scene) else { return }
        AppState.shared.selection = item

        let path = obj["path"] as? String ?? ""
        guard !path.isEmpty else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
            Task { @MainActor in
                do {
                    try ShotRenderer.render(scene: scene, to: path)
                    print("[MacTools] offscreen shot: \(path)")
                } catch {
                    print("[MacTools] offscreen shot failed: \(error.localizedDescription)")
                }
            }
        }
    }
}

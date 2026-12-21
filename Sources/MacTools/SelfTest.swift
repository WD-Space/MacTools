import Foundation

/// 发布门禁：纯逻辑自检，不依赖 GUI / TCC 授权。
enum SelfTest {
    static func run() async -> Int32 {
        let checks: [(String, () throws -> Bool)] = [
            ("滚动策略编解码", checkScrollPolicy),
            ("滚动惯性累加与反向转向", checkScrollAccumulate),
            ("默认与按 App 速率倍率", checkAppSpeedRate),
            ("系统命令白名单", checkSystemBinaries),
            ("文件模板", checkTemplates),
            ("新建文件目录校验", checkDirectoryValidation)
        ]
        var failed = 0
        for (name, body) in checks {
            do {
                if try body() {
                    print("  ✓ \(name)")
                } else {
                    print("  ✗ \(name)"); failed += 1
                }
            } catch {
                print("  ✗ \(name)：\(error.localizedDescription)"); failed += 1
            }
        }
        if failed == 0 {
            print("✓ 自检全绿（\(checks.count) 项）")
        }
        return failed == 0 ? 0 : 1
    }

    private static func checkScrollPolicy() throws -> Bool {
        var p = ScrollPolicy()
        p.enabled = true
        p.smoothEnabled = false
        p.appSpeedRates = ["com.example.chat": 0.5]
        let data = try JSONEncoder().encode(p)
        guard let back = try? JSONDecoder().decode(ScrollPolicy.self, from: data), back == p else {
            return false
        }
        let legacy = #"{"enabled":true,"invertVertical":true,"smoothMinStep":8,"accelerationKey":"control"}"#
        guard let old = try? JSONDecoder().decode(ScrollPolicy.self, from: Data(legacy.utf8)),
              old.enabled, old.smoothEnabled, old.defaultSpeed == 1.0,
              old.appSpeedRates.isEmpty else { return false }
        return true
    }

    private static func checkScrollAccumulate() throws -> Bool {
        func acc(current: Double, incoming: Double) -> Double {
            ScrollSmoother.accumulate(current: current, incoming: incoming)
        }
        // 同向累加
        guard acc(current: 10, incoming: 4) == 14,
              acc(current: -10, incoming: -4) == -14,
              acc(current: 0, incoming: 5) == 5 else { return false }
        // 反向立即丢弃旧惯性，用新位移作为起点
        guard acc(current: 40, incoming: -16) == -16,
              acc(current: -40, incoming: 16) == 16 else { return false }
        // 上限钳制
        guard acc(current: 1999, incoming: 50) == 2000,
              acc(current: -1999, incoming: -50) == -2000 else { return false }
        return true
    }

    private static func checkAppSpeedRate() throws -> Bool {
        func rate(for bundleID: String?, in rates: [String: Double],
                  `default` defaultValue: Double) -> Double {
            ScrollEngine.speedRate(for: bundleID, in: rates, default: defaultValue)
        }
        let table = ["com.example.chat": 0.5, "com.apple.Safari": 0.1, "com.bad": 9]
        // 有覆盖用覆盖；未配置 / 无 bundle id 走默认值
        guard rate(for: "com.example.chat", in: table, default: 1.0) == 0.5,
              rate(for: nil, in: table, default: 1.2) == 1.2,
              rate(for: "com.unknown", in: table, default: 1.2) == 1.2 else { return false }
        // 越界钳制到统一速率区间
        guard rate(for: "com.apple.Safari", in: table,
                   default: 1.0) == ScrollPolicy.minSpeed,
              rate(for: "com.bad", in: table, default: 1.0) == ScrollPolicy.maxSpeed,
              rate(for: nil, in: [:], default: 9) == ScrollPolicy.maxSpeed else { return false }
        // 策略编解码保留默认速率与速率表
        var p = ScrollPolicy()
        p.defaultSpeed = 1.4
        p.appSpeedRates = ["com.example.chat": 0.5]
        guard let back = try? JSONDecoder().decode(ScrollPolicy.self,
                from: JSONEncoder().encode(p)),
              back.defaultSpeed == 1.4,
              back.appSpeedRates["com.example.chat"] == 0.5 else { return false }
        return true
    }

    private static func checkSystemBinaries() throws -> Bool {
        !SystemBinaries.all.isEmpty
            && Set(SystemBinaries.all).count == SystemBinaries.all.count
            && SystemBinaries.all.allSatisfy { $0.hasPrefix("/") }
    }

    private static func checkTemplates() throws -> Bool {
        let ids = Set(FileTemplate.all.map(\.id))
        let exts = Set(FileTemplate.all.map(\.ext))
        return ids.count == FileTemplate.all.count
            && exts.count == FileTemplate.all.count
            && FileTemplate.find("txt")?.ext == "txt"
            && FileTemplate.find("bogus") == nil
    }

    private static func checkDirectoryValidation() throws -> Bool {
        let tmp = NSTemporaryDirectory()
        guard (try? NewFileTool.validatedDirectory(tmp)) != nil else { return false }
        if (try? NewFileTool.validatedDirectory("/Applications")) != nil { return false }
        if (try? NewFileTool.validatedDirectory("/tmp/../../etc")) != nil { return false }
        return true
    }
}

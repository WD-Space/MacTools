// 基线值入库，保证干净 clone 可直接 swift build / --self-test。
// build_app.sh 打包时临时覆盖为当日构建号，并在退出前还原本文件。
import Foundation
enum HostBuild {
    nonisolated static let current: Int = 2026110501
}

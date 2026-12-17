// 基线值入库，保证干净 clone 可直接 swift build / --self-test。
// build_app.sh 打包时临时覆盖为日期制版本号，并在退出前还原本文件。
import Foundation
enum AppVersion {
    nonisolated static let display = "dev"
    nonisolated static let short = "dev"
}

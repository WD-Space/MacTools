import Foundation

enum Usage {
    static let text = """
    MacTools — 常用 Mac 工具，直接内置

    用法：
      mactools                          打开图形界面
      mactools --help                   显示本帮助
      mactools --version                显示版本与 build
      mactools --self-test              运行内部自检（退出码 0/1）
      mactools --backends               列出系统命令绝对路径与就绪状态
      mactools --new-file --template <id> --name <n> [--dir <abs>]
                                       在指定目录按模板新建文件（非交互）
      mactools --new-file --choose [--dir <abs>]
                                       弹出模板选择面板

    内置工具：鼠标滚动、解压、新建文件。

    图形界面快捷键（无需任何系统授权）：
      ⌃⌥⌘N                           随时弹出「新建文件」模板面板
      右键 Dock 上的 MacTools 图标     在桌面直接新建各类文件
    """
}

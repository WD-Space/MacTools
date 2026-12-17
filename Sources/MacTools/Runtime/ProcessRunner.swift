import Foundation

private final class OutputBox: @unchecked Sendable {
    private let lock = NSLock()
    private var out = Data()
    private var err = Data()
    func appendOut(_ d: Data) { lock.lock(); out.append(d); lock.unlock() }
    func appendErr(_ d: Data) { lock.lock(); err.append(d); lock.unlock() }
    var stdout: String { lock.lock(); defer { lock.unlock() }; return String(data: out, encoding: .utf8) ?? "" }
    var stderr: String { lock.lock(); defer { lock.unlock() }; return String(data: err, encoding: .utf8) ?? "" }
}

private final class FlagBox: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    func set() { lock.lock(); value = true; lock.unlock() }
    var get: Bool { lock.lock(); defer { lock.unlock() }; return value }
}

/// 子进程执行器。
///
/// 与常见 `readDataToEndOfFile()` 写法的关键差别：**启动前就开两个后台线程持续读
/// stdout/stderr**。若等进程退出后才读管道，持续输出的子进程会填满 64KB 管道
/// 缓冲 → 子进程阻塞 → 永不退出 → 误判超时。这里用阻塞读 + DispatchGroup 规避，
/// 且不经 shell。
enum ProcessRunner {

    static func run(_ spec: ProcessSpec) async throws -> ProcessOutput {
        guard spec.executablePath.hasPrefix("/") else {
            throw ToolError("可执行文件必须是绝对路径：\(spec.executablePath)")
        }
        guard FileManager.default.isExecutableFile(atPath: spec.executablePath) else {
            throw ToolError("后端不可执行或不存在：\(spec.executablePath)")
        }

        return try await withCheckedThrowingContinuation { (cont: CheckedContinuation<ProcessOutput, Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: spec.executablePath)
                process.arguments = spec.arguments
                let env: [String: String] = spec.environment.isEmpty
                    ? ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
                       "HOME": NSHomeDirectory(),
                       "LANG": "en_US.UTF-8"]
                    : spec.environment
                // 显式收窄环境：不继承 DYLD_INSERT_LIBRARIES 之类注入变量。
                process.environment = env
                if let dir = spec.workingDirectory {
                    process.currentDirectoryURL = URL(fileURLWithPath: dir, isDirectory: true)
                }

                let outPipe = Pipe(), errPipe = Pipe(), inPipe = Pipe()
                process.standardOutput = outPipe
                process.standardError = errPipe
                process.standardInput = inPipe

                let box = OutputBox()
                let group = DispatchGroup()
                group.enter()
                DispatchQueue.global().async {
                    box.appendOut(outPipe.fileHandleForReading.readDataToEndOfFile())
                    group.leave()
                }
                group.enter()
                DispatchQueue.global().async {
                    box.appendErr(errPipe.fileHandleForReading.readDataToEndOfFile())
                    group.leave()
                }

                do {
                    try process.run()
                } catch {
                    outPipe.fileHandleForWriting.closeFile()
                    errPipe.fileHandleForWriting.closeFile()
                    inPipe.fileHandleForWriting.closeFile()
                    cont.resume(throwing: ToolError("启动子进程失败：\(error.localizedDescription)"))
                    return
                }

                if let data = spec.stdinData, !data.isEmpty {
                    inPipe.fileHandleForWriting.write(data)
                }
                inPipe.fileHandleForWriting.closeFile()

                let timedOut = FlagBox()
                let timer = DispatchSource.makeTimerSource(queue: DispatchQueue.global())
                timer.schedule(deadline: .now() + max(1, spec.timeoutSec))
                timer.setEventHandler {
                    if process.isRunning { timedOut.set(); process.terminate() }
                }
                timer.resume()

                process.waitUntilExit()
                timer.cancel()
                group.wait()

                let result = ProcessOutput(exitCode: process.terminationStatus,
                                           stdout: box.stdout,
                                           stderr: box.stderr)
                if timedOut.get {
                    cont.resume(throwing: ToolError("命令超时（\(Int(spec.timeoutSec))s）：\(spec.executablePath)"))
                } else {
                    cont.resume(returning: result)
                }
            }
        }
    }
}

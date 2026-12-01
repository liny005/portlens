import Foundation

/// 子进程执行器 统一环境变量 超时与输出采集
enum ProcessRunner {

    /// 子进程环境 强制 C 区域避免输出被本地化
    private static let env = ["LC_ALL": "C"]

    /// 超时后等待子进程退出的宽限 过后补 SIGKILL
    private static let killGrace: TimeInterval = 1

    /// 运行命令的详细结果 包含退出码与标准错误
    struct Output {

        /// 退出码
        var status: Int32 = -1

        /// 标准输出
        var stdout: String = ""

        /// 标准错误
        var stderr: String = ""

        /// 是否成功退出
        var isSuccess: Bool { status == 0 }
    }

    /// 运行命令并采集标准输出与标准错误 两路管道各自并发读取 输出超过缓冲也不会卡死 超时是硬上限
    static func runFull(_ path: String, _ arguments: [String], timeout: TimeInterval = 2) -> Output {
        let outPipe = Pipe()
        let errPipe = Pipe()
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.environment = env
        process.standardOutput = outPipe
        process.standardError = errPipe
        do {
            try process.run()
        } catch {
            var output = Output()
            output.stderr = String(localized: "无法启动 \(path)：\(error.localizedDescription)")
            return output
        }
        // 两路读取放在并发队列上 各自独立阻塞 互不等待
        let outBox = DataBox()
        let errBox = DataBox()
        let group = DispatchGroup()
        let queue = DispatchQueue(label: "portlens.pipe.reader", qos: .utility, attributes: .concurrent)
        group.enter()
        queue.async {
            outBox.data = outPipe.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }
        group.enter()
        queue.async {
            errBox.data = errPipe.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }
        // 等待退出 超时先 SIGTERM 宽限后 SIGKILL 保证不会永久挂起
        let deadline = Date().addingTimeInterval(timeout)
        var timedOut = false
        while process.isRunning {
            if Date() > deadline {
                timedOut = true
                process.terminate()
                LogFactory.collect.error("timeout \(path, privacy: .public)")
                break
            }
            Thread.sleep(forTimeInterval: 0.005)
        }
        if timedOut {
            // 给忽略 SIGTERM 的子进程一个宽限 再强杀
            let killDeadline = Date().addingTimeInterval(killGrace)
            while process.isRunning, Date() < killDeadline {
                Thread.sleep(forTimeInterval: 0.005)
            }
            if process.isRunning {
                kill(process.processIdentifier, SIGKILL)
            }
            process.waitUntilExit()
        }
        // 子进程已退出 管道随之关闭 读取自然结束 封顶等待防止异常情况下挂住
        _ = group.wait(timeout: .now() + .seconds(2))
        var output = Output()
        output.status = timedOut ? -1 : process.terminationStatus
        output.stdout = String(data: outBox.data, encoding: .utf8) ?? ""
        output.stderr = timedOut ? String(localized: "超时") : String(data: errBox.data, encoding: .utf8) ?? ""
        return output
    }

    /// 异步运行命令并采集标准输出与标准错误 后台线程执行
    static func runFullAsync(_ path: String, _ arguments: [String], timeout: TimeInterval = 30) async -> Output {
        await Task.detached(priority: .utility) {
            runFull(path, arguments, timeout: timeout)
        }.value
    }

    /// 运行命令并等待退出 返回标准输出字符串 超时或失败返回 nil
    static func run(_ path: String, _ arguments: [String], timeout: TimeInterval = 2) -> String? {
        let output = runFull(path, arguments, timeout: timeout)
        guard output.isSuccess, !output.stdout.isEmpty else { return nil }
        return output.stdout
    }

    /// 异步运行命令 后台线程执行 不阻塞调用方
    static func runAsync(_ path: String, _ arguments: [String], timeout: TimeInterval = 2) async -> String? {
        await Task.detached(priority: .utility) {
            run(path, arguments, timeout: timeout)
        }.value
    }
}

/// 跨线程收集管道数据的容器 各路读取互不干扰
final class DataBox {

    /// 读取到的数据
    var data = Data()
}

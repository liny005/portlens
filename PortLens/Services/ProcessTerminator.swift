import Darwin
import Foundation

/// 终止流程的结果
enum KillOutcome: Equatable {

    /// 已终止 端口已释放
    case ok

    /// 进程已终止 但端口被重新拉起的进程占用
    case respawned(name: String, pid: Int)

    /// 用户取消了管理员授权
    case cancelledAuth

    /// 等待超时 进程未退出
    case timeout

    /// 复核未通过 终止已中止
    case aborted(String)

    /// 终止失败 附原因
    case failed(String)
}

/// 终止流程执行器 保护名单 复核 信号 退出等待 提权
final class ProcessTerminator {

    /// 保护名单 可执行文件名集合 绝不允许终止 按文件名匹配而非展示名 展示名来自 Info.plist 本地化后会失效
    private static let protectedExecutables: Set<String> = ["kernel_task", "WindowServer", "loginwindow"]

    /// 管理员授权框的等待上限 交互式输入密码需要足够时间
    private static let elevateTimeout: TimeInterval = 300

    /// 等待退出的最长秒数 超时后由界面决定是否强制
    private static let waitLimit: TimeInterval = 3

    /// 进程信息库 终止后查询新的占用者
    private let store: ProcessStore

    /// 初始化时注入进程信息库
    init(store: ProcessStore) {
        self.store = store
    }

    /// 判断是否受保护进程 保护名单与编号 0 和 1 匹配可执行文件名
    static func isProtected(pid: Int, name: String?, exe: String? = nil) -> Bool {
        if pid <= 1 { return true }
        // 优先按可执行文件名判断 退回展示名 以兼容可执行路径不可读的情况
        let base = exe.map { ($0 as NSString).lastPathComponent }
        if let base { return protectedExecutables.contains(base) }
        if let name { return protectedExecutables.contains(name) }
        return false
    }

    /// 执行终止流程 复核 发信号 等待退出 检测重拉起
    func terminate(row: PortRow, force: Bool) async -> KillOutcome {
        // 已退出的行编号不可信 入口直接拒绝
        guard !row.exited else { return .aborted(String(localized: "进程已退出 编号不可信")) }
        let pid = row.pid
        if ProcessTerminator.isProtected(pid: pid, name: row.process?.name, exe: row.process?.exe) {
            return .aborted(String(localized: "系统关键进程 不允许终止"))
        }
        // 终止前复核 PID 唯一标识 编号加启动时刻 覆盖 PID 复用
        guard let current = DarwinProcess.info(pid: pid) else {
            return .aborted(String(localized: "进程已不存在 终止已中止"))
        }
        if let expected = row.process?.uniqKey, expected != "\(pid)-\(current.startSeconds)" {
            return .aborted(String(localized: "进程编号已被复用 终止已中止"))
        }
        // 本用户进程复核端口归属 其他用户进程无法复核
        if row.process?.uid == Int(getuid()) {
            if let owned = DarwinProcess.ownsPort(pid: pid, port: row.port, proto: row.proto), owned == false {
                return .aborted(String(localized: "端口归属复核未通过 该进程已不持有端口 \(String(row.port))"))
            }
        }
        let signal: Int32 = force ? SIGKILL : SIGTERM
        let signalName = force ? "KILL" : "TERM"
        if row.process?.uid == Int(getuid()) {
            // 本用户进程直接发信号
            if kill(pid_t(pid), signal) != 0 {
                return .failed(String(localized: "发送信号失败 errno \(String(Int(errno)))"))
            }
        } else {
            // 其他用户进程单次提权 密码框由系统绘制
            let elevated = await elevate(pid: pid, signalName: signalName)
            if elevated != .ok { return elevated }
        }
        // 轮询等待退出 最长 3 秒
        let deadline = Date().addingTimeInterval(ProcessTerminator.waitLimit)
        while Date() < deadline {
            if !DarwinProcess.isAlive(pid: pid) {
                return await checkRespawn(row: row, killedPid: pid)
            }
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
        if DarwinProcess.isAlive(pid: pid) {
            return .timeout
        }
        return await checkRespawn(row: row, killedPid: pid)
    }

    /// 组装提权命令 编号先校验为纯整数 信号取白名单常量 不接受自由文本
    private func elevate(pid: Int, signalName: String) async -> KillOutcome {
        let script = "do shell script \"/bin/kill -\(signalName) \(pid)\" with administrator privileges"
        let output = await ProcessRunner.runFullAsync("/usr/bin/osascript", ["-e", script], timeout: ProcessTerminator.elevateTimeout)
        if output.isSuccess { return .ok }
        let message = output.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
        // 授权取消在不同语言下文案不同 按关键词识别
        if message.lowercased().contains("cancel") || message.contains("取消") {
            return .cancelledAuth
        }
        LogFactory.kill.error("elevate failed \(message, privacy: .public)")
        return .failed(String(localized: "管理员授权执行失败 \(message)"))
    }

    /// 重拉起检测的宽限期 进程死后守护方拉起新进程需要几百毫秒 立刻查端口会落在空窗期误判成功
    private static let respawnGrace: TimeInterval = 1.2

    /// 终止成功后复查端口 宽限期内每 200 毫秒采样一次 一旦发现新占用即判定重拉起 结果以端口是否被重新占用为准
    private func checkRespawn(row: PortRow, killedPid: Int) async -> KillOutcome {
        let deadline = Date().addingTimeInterval(ProcessTerminator.respawnGrace)
        var owner: RawPortEntry?
        while true {
            // 排除已死编号 只认新的占用者 同一端口多地址族取第一个
            let owners = await NetstatProvider.portOwners(port: row.port, proto: row.proto, timeout: 1.2)
            owner = owners.first(where: { $0.pid != killedPid })
            if owner != nil || Date() >= deadline { break }
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
        guard let newOwner = owner else { return .ok }
        let name = await Task.detached(priority: .utility) { [self] in
            store.record(pid: newOwner.pid)?.name ?? String(localized: "未知进程")
        }.value
        return .respawned(name: name, pid: newOwner.pid)
    }
}

import Foundation

/// 命令行验证工具 验证数据采集与系统接口 不依赖界面
@main
enum ProbeMain {

    /// 入口 无参数时转储快照 指定参数时验证单项接口
    static func main() async {
        let args = CommandLine.arguments
        if args.contains("--help") || args.contains("-h") {
            printHelp()
            return
        }
        if let flag = args.first(where: { $0 == "--pid" || $0 == "--own" }) {
            if flag == "--pid" {
                runPidCheck(args)
            } else {
                runOwnershipCheck(args)
            }
            return
        }
        await runSnapshotDump()
    }

    /// 转储一次完整快照 打印行 统计与耗时
    static func runSnapshotDump() async {
        let store = ProcessStore()
        let builder = SnapshotBuilder(store: store)
        let started = Date()
        guard let snapshot = await builder.collect(previousKeys: []) else {
            print("FAIL netstat 解析失败或超时")
            Foundation.exit(1)
        }
        let elapsed = Date().timeIntervalSince(started) * 1000
        let tcp = snapshot.rows.filter { $0.proto == "TCP" }.count
        let udp = snapshot.rows.filter { $0.proto == "UDP" }.count
        let root = Set(snapshot.rows.filter { $0.process?.uid == 0 && !$0.exited }.map(\.pid)).count
        let exited = snapshot.rows.filter(\.exited).count
        print("OK rows=\(snapshot.rows.count) tcp=\(tcp) udp=\(udp) rootPids=\(root) exited=\(exited) elapsedMs=\(Int(elapsed))")
        print()
        guard ProcessInfo.processInfo.environment["SKIP_TABLE"] == nil else { return }
        print(String(format: "%-6@ %-5@ %-22@ %-22@ %-7@ %-9@ %-11@ %-8@ %@",
                     "PROTO", "PORT", "NAME", "ADDR", "PID", "RSS", "UPTIME", "FAMILIES", "EXE"))
        for row in snapshot.rows {
            let uptime = row.process?.start.map { Format.duration(Int(Date().timeIntervalSince($0))) } ?? "-"
            let rss = Format.memory(row.process?.rssKB)
            print(String(format: "%-6@ %-5d %-22@ %-22@ %-7d %-9@ %-11@ %-8@ %@",
                         row.proto,
                         row.port,
                         String((row.process?.name ?? "已退出").prefix(22)),
                         String(row.addr.prefix(22)),
                         row.pid,
                         rss.isEmpty ? "-" : rss,
                         String(uptime.prefix(11)),
                         String(row.families.prefix(8)),
                         row.process?.exe.map { homeAbbreviated($0) } ?? "-"))
        }
    }

    /// 家目录缩写 用户贴到 issue 时不泄露本机目录结构
    static func homeAbbreviated(_ path: String) -> String {
        let home = NSHomeDirectory()
        return path.hasPrefix(home) ? "~" + path.dropFirst(home.count) : path
    }

    /// 打印用法
    static func printHelp() {
        print("""
        PortLensProbe 数据采集诊断工具

        用法
          PortLensProbe                          转储全部监听端口
          PortLensProbe --pid <pid>               查单个进程 基础信息 路径 内存
          PortLensProbe --own <pid> <port> <tcp|udp>  复核端口归属

        环境变量
          SKIP_TABLE=1                           只打印统计行 不打印表格

        输出中家目录缩写为 ~ 可直接贴到 issue
        """)
    }

    /// 验证单个进程的系统接口 基础信息 路径 内存
    static func runPidCheck(_ args: [String]) {
        guard let index = args.firstIndex(of: "--pid"), args.count > index + 1, let pid = Int(args[index + 1]) else {
            print("usage probe --pid <pid>")
            return
        }
        guard let info = DarwinProcess.info(pid: pid) else {
            print("FAIL 进程不存在或 kinfo 读取失败 pid=\(pid)")
            return
        }
        print("OK kinfo pid=\(info.pid) comm=\(info.comm) ruid=\(info.ruid) uid=\(info.uid) ppid=\(info.ppid) start=\(info.startSeconds)")
        if let path = DarwinProcess.executablePath(pid: pid) {
            print("OK path \(path)")
        } else {
            print("FAIL path 读取失败")
        }
        if let usage = DarwinProcess.memoryUsage(pid: pid) {
            print("OK rusage residentBytes=\(usage.residentBytes) footprintBytes=\(usage.footprintBytes)")
        } else {
            print("SKIP rusage 不可读 属主不同或已退出")
        }
        let store = ProcessStore()
        if let record = store.record(pid: pid) {
            print("OK record name=\(record.name) kind=\(record.kind) rssKB=\(record.rssKB.map(String.init) ?? "-") uniq=\(record.uniqKey ?? "-")")
        }
    }

    /// 验证端口归属复核 结果为真 假或无法复核
    static func runOwnershipCheck(_ args: [String]) {
        let pidIndex = args.firstIndex(of: "--own")
        guard let pidIndex, args.count > pidIndex + 3,
              let pid = Int(args[pidIndex + 1]),
              let port = Int(args[pidIndex + 2]) else {
            print("usage probe --own <pid> <port> <tcp|udp>")
            return
        }
        let proto = args[pidIndex + 3].uppercased() == "UDP" ? "UDP" : "TCP"
        if let owned = DarwinProcess.ownsPort(pid: pid, port: port, proto: proto) {
            print("OK ownership pid=\(pid) port=\(port) proto=\(proto) owned=\(owned)")
        } else {
            print("SKIP ownership 无法复核 属主不同或接口不可用")
        }
    }
}

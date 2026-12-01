import Foundation

/// netstat 输出的一条原始记录 协议 端口 进程编号 地址族 主机
struct RawPortEntry {

    /// 协议 TCP 或 UDP
    var proto: String = ""

    /// 端口号
    var port: Int = 0

    /// 创建者进程编号
    var pid: Int = 0

    /// 地址族 4 或 6
    var family: Int = 4

    /// 本地主机 星号表示任意地址 IPv6 带方括号
    var host: String = ""
}

/// 端口与 PID 映射主源 两次 netstat 查询并解析文本
enum NetstatProvider {

    /// 并发执行 TCP 与 UDP 查询 返回原始端口记录 任一失败整体返回 nil
    static func ports(timeout: TimeInterval) async -> [RawPortEntry]? {
        async let tcpOutput = ProcessRunner.runAsync("/usr/sbin/netstat", ["-anv", "-p", "tcp"], timeout: timeout)
        async let udpOutput = ProcessRunner.runAsync("/usr/sbin/netstat", ["-anv", "-p", "udp"], timeout: timeout)
        guard let tcpText = await tcpOutput, let udpText = await udpOutput else { return nil }
        guard let tcpRows = parse(tcpText, isTCP: true),
              let udpRows = parse(udpText, isTCP: false) else { return nil }
        return tcpRows + udpRows
    }

    /// 快速查询某个端口当前的占用者 用于终止后的重拉起检测
    static func portOwners(port: Int, proto: String, timeout: TimeInterval) async -> [RawPortEntry] {
        guard let all = await ports(timeout: timeout) else { return [] }
        return all.filter { $0.port == port && $0.proto == proto }
    }

    /// 解析 netstat 文本输出 解析失败返回 nil 触发整次采集失败
    private static func parse(_ output: String, isTCP: Bool) -> [RawPortEntry]? {
        var rows: [RawPortEntry] = []
        var headerSeen = false
        for line in output.split(separator: "\n") {
            let fields = line.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
            if fields.isEmpty { continue }
            if fields.first == "Proto" {
                // 跳过标题与表头行 空列在空白切分后会塌缩 表头列名不可直接定位
                headerSeen = true
                continue
            }
            guard headerSeen else { continue }
            // 按编号列位置校验列数 编号列与其后的校验列都必须存在
            let pidIndex = isTCP ? 10 : 9
            guard fields.count > pidIndex + 1 else { continue }
            guard let families = protoFamilies(fields[0], isTCP: isTCP) else { continue }
            // 编号取合理上限 防止 netstat 增删列后把别的数值列当成编号
            guard let pid = Int(fields[pidIndex]), pid > 0, pid <= 999_999,
                  Int(fields[pidIndex + 1]) != nil else { continue }
            if isTCP {
                // TCP 数据行第 6 列是状态 只保留监听
                guard fields[5] == "LISTEN" else { continue }
            }
            let (host, port) = splitLocal(fields[3])
            guard port > 0 else { continue }
            // 双栈条目按两个地址族各记一条 合并时归为一行
            for family in families {
                var entry = RawPortEntry()
                entry.proto = isTCP ? "TCP" : "UDP"
                entry.port = port
                entry.pid = pid
                entry.family = family
                entry.host = host
                rows.append(entry)
            }
        }
        guard headerSeen else { return nil }
        return rows
    }

    /// 识别协议列取值 提取地址族 单栈返回一项 双栈返回两项 不匹配返回 nil
    private static func protoFamilies(_ token: String, isTCP: Bool) -> [Int]? {
        let prefix = isTCP ? "tcp" : "udp"
        guard token.hasPrefix(prefix) else { return nil }
        let suffix = String(token.dropFirst(prefix.count))
        if suffix == "46" { return [4, 6] }
        if suffix == "4" { return [4] }
        if suffix == "6" { return [6] }
        return nil
    }

    /// 切分本地地址 末段是端口 前缀是主机 星号或点分地址或方括号 IPv6
    private static func splitLocal(_ local: String) -> (host: String, port: Int) {
        guard let dot = local.lastIndex(of: ".") else { return ("", 0) }
        let host = String(local[local.startIndex..<dot])
        let portText = String(local[local.index(after: dot)...])
        guard let port = Int(portText) else { return ("", 0) }
        return (host, port)
    }
}

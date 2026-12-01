import Foundation

/// 合并端口表与进程库 产出不可变快照 按行键与上一份快照做差量
final class SnapshotBuilder {

    /// 进程信息库
    private let store: ProcessStore

    /// 初始化时注入进程信息库
    init(store: ProcessStore) {
        self.store = store
    }

    /// 采集一次 产出快照 采集失败返回 nil 失败时保留上一份快照
    func collect(previousKeys: Set<String>) async -> Snapshot? {
        guard let raw = await NetstatProvider.ports(timeout: 1.2) else { return nil }
        var order: [String] = []
        var protoByGroup: [String: String] = [:]
        var portByGroup: [String: Int] = [:]
        var pidByGroup: [String: Int] = [:]
        var familiesByGroup: [String: Set<Int>] = [:]
        var wildcardByGroup: [String: Bool] = [:]
        var v4HostByGroup: [String: String] = [:]
        var v6HostByGroup: [String: String] = [:]
        // 同 PID 同端口的 v4 与 v6 条目合并为一行 通配主机不区分地址族 按原始条目记录
        for entry in raw {
            let key = PortRow.key(proto: entry.proto, port: entry.port, pid: entry.pid)
            if protoByGroup[key] == nil {
                order.append(key)
                protoByGroup[key] = entry.proto
                portByGroup[key] = entry.port
                pidByGroup[key] = entry.pid
                familiesByGroup[key] = []
            }
            familiesByGroup[key]?.insert(entry.family)
            if entry.host == "*" {
                wildcardByGroup[key] = true
            } else if entry.family == 6 {
                // IPv6 展示统一带方括号
                v6HostByGroup[key] = entry.host.hasPrefix("[") ? entry.host : "[\(entry.host)]"
            } else {
                v4HostByGroup[key] = entry.host
            }
        }
        let pids = Set(pidByGroup.values)
        let records = await Task.detached(priority: .utility) { [self] in
            store.records(pids: Array(pids))
        }.value
        var rows: [PortRow] = []
        for key in order {
            var row = PortRow()
            row.id = key
            row.proto = protoByGroup[key] ?? "TCP"
            row.port = portByGroup[key] ?? 0
            row.pid = pidByGroup[key] ?? 0
            let families = familiesByGroup[key] ?? []
            let hasV4 = families.contains(4)
            let hasV6 = families.contains(6)
            row.v46 = hasV4 && hasV6
            row.families = familiesText(hasV4: hasV4, hasV6: hasV6)
            row.addr = addressText(wildcard: wildcardByGroup[key] == true,
                                   v4: v4HostByGroup[key],
                                   v6: v6HostByGroup[key],
                                   port: row.port)
            if let record = records[row.pid], !record.exited {
                row.process = record
            }
            row.isNew = !previousKeys.contains(key)
            rows.append(row)
        }
        // 按端口升序 同端口相邻
        rows.sort { a, b in
            a.port != b.port ? a.port < b.port : a.pid < b.pid
        }
        store.trim(keeping: pids)
        var snapshot = Snapshot()
        snapshot.rows = rows
        snapshot.takenAt = Date()
        return snapshot
    }

    /// 地址族展示文本
    private func familiesText(hasV4: Bool, hasV6: Bool) -> String {
        if hasV4 && hasV6 { return String(localized: "IPv4 与 IPv6") }
        if hasV6 { return "IPv6" }
        return "IPv4"
    }

    /// 本地地址展示文本 优先任意地址 其次 IPv4 点分地址
    private func addressText(wildcard: Bool, v4: String?, v6: String?, port: Int) -> String {
        if wildcard { return "*:\(port)" }
        if let v4 { return "\(v4):\(port)" }
        if let v6 { return "\(v6):\(port)" }
        return "*:\(port)"
    }
}

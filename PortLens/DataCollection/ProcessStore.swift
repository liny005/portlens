import AppKit
import Foundation

/// 进程信息库 按编号批量查询并缓存 每轮刷新内存 缓存在进程消失时清理
/// 采集与终止后复查会并发访问 内部用串行队列保护
final class ProcessStore {

    /// 串行队列 保护缓存字典的读写
    private let queue = DispatchQueue(label: "com.portlens.processstore")

    /// 进程记录缓存 键为进程编号
    private var cache: [Int: ProcessRecord] = [:]

    /// 应用图标缓存 键为进程唯一标识 仅主线程访问
    private var iconCache: [String: NSImage] = [:]

    /// 批量查询进程记录 按属主分流 本用户走 libproc 其他用户批量走 ps
    func records(pids: [Int]) -> [Int: ProcessRecord] {
        queue.sync { recordsLocked(pids: pids) }
    }

    /// 读取单个进程记录 供终止后的重拉起检测
    func record(pid: Int) -> ProcessRecord? {
        records(pids: [pid])[pid]
    }

    /// 进程图标 应用取系统应用图标 命令行用通用可执行图标 结果按唯一标识缓存
    func icon(for record: ProcessRecord) -> NSImage {
        let key = record.uniqKey.flatMap { $0.isEmpty ? nil : $0 } ?? "\(record.pid)"
        if let cached = iconCache[key] { return cached }
        var image: NSImage
        if record.kind == "app", let path = record.exe, let range = path.range(of: ".app/") {
            let bundlePath = String(path[..<range.upperBound])
            image = NSWorkspace.shared.icon(forFile: bundlePath)
        } else {
            image = NSImage(systemSymbolName: "terminal", accessibilityDescription: nil) ?? NSImage()
        }
        image.size = NSSize(width: 16, height: 16)
        iconCache[key] = image
        return image
    }

    /// 清理不在当前编号集合里的缓存 进程消失时释放记录 图标缓存单独裁剪
    func trim(keeping pids: Set<Int>) {
        queue.sync {
            let stale = cache.keys.filter { !pids.contains($0) }
            for pid in stale {
                cache[pid] = nil
            }
        }
    }

    /// 裁剪图标缓存 仅主线程调用 由采集结果驱动
    func trimIcons(keeping keys: Set<String>) {
        let stale = iconCache.keys.filter { !keys.contains($0) }
        for key in stale {
            iconCache[key] = nil
        }
    }

    /// 查询实现 调用方须持有队列
    private func recordsLocked(pids: [Int]) -> [Int: ProcessRecord] {
        var results: [Int: ProcessRecord] = [:]
        var otherUserPids: [Int] = []
        let mine = Int(getuid())
        for pid in pids {
            // 每轮重新读取进程基本信息 编号被复用时启动时刻会变 以此识别新进程
            guard let kinfo = DarwinProcess.info(pid: pid) else {
                // 进程已退出 记录为不可信
                var exited = ProcessRecord()
                exited.pid = pid
                exited.exited = true
                cache[pid] = exited
                results[pid] = exited
                continue
            }
            let uniqKey = "\(pid)-\(kinfo.startSeconds)"
            var record = cache[pid].flatMap { $0.uniqKey == uniqKey ? $0 : nil } ?? ProcessRecord()
            record.pid = pid
            record.uid = kinfo.uid
            record.uniqKey = uniqKey
            record.exited = false
            if record.exe == nil || record.name.isEmpty {
                let path = DarwinProcess.executablePath(pid: pid)
                record.exe = path
                record.kind = path?.contains(".app/Contents/MacOS") == true ? "app" : "cli"
                record.name = displayName(path: path, comm: kinfo.comm)
            }
            record.start = kinfo.startSeconds > 0 ? Date(timeIntervalSince1970: TimeInterval(kinfo.startSeconds)) : nil
            // 本用户进程每轮重读内存 一次系统调用开销很小
            if kinfo.uid == mine, let usage = DarwinProcess.memoryUsage(pid: pid) {
                record.rssKB = usage.residentBytes / 1024
                record.footprintBytes = usage.footprintBytes
            } else {
                otherUserPids.append(pid)
            }
            cache[pid] = record
            results[pid] = record
        }
        // 其他用户进程的常驻内存只能借助 ps 私有授权
        fillRSSFromPS(pids: otherUserPids, into: &results)
        return results
    }

    /// 解析展示名 应用包读 Info.plist 的显示名 失败退回可执行文件名 再退回 comm
    private func displayName(path: String?, comm: String) -> String {
        if let path {
            let base = (path as NSString).lastPathComponent
            if path.contains(".app/Contents/MacOS"), let range = path.range(of: ".app/") {
                let bundlePath = String(path[..<range.upperBound])
                if let bundle = Bundle(path: bundlePath),
                   let name = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
                   ?? bundle.object(forInfoDictionaryKey: "CFBundleName") as? String,
                   !name.isEmpty {
                    return name
                }
            }
            if !base.isEmpty { return base }
        }
        return comm.isEmpty ? String(localized: "未知进程") : comm
    }

    /// 批量读取其他用户进程的常驻内存 ps 带系统私有授权 普通应用无法自行取得 每轮覆盖旧值
    private func fillRSSFromPS(pids: [Int], into results: inout [Int: ProcessRecord]) {
        guard !pids.isEmpty else { return }
        let list = pids.map(String.init).joined(separator: ",")
        guard let output = ProcessRunner.run("/bin/ps", ["-o", "pid=,rss=", "-p", list], timeout: 2) else { return }
        var rssByPid: [Int: Int] = [:]
        for line in output.split(separator: "\n") {
            let fields = line.split(separator: " ", omittingEmptySubsequences: true)
            guard fields.count == 2, let pid = Int(fields[0]), let rss = Int(fields[1]) else { continue }
            rssByPid[pid] = rss
        }
        for pid in pids {
            guard var record = results[pid], let rss = rssByPid[pid] else { continue }
            record.rssKB = rss
            results[pid] = record
            cache[pid] = record
        }
    }
}

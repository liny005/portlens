import Foundation

/// 展示层格式化 内存 时长 相对时间 路径省略
enum Format {

    /// 主目录缩写符号
    private static let home = NSHomeDirectory()

    /// 路径省略后允许的最大长度
    private static let pathLimit = 42

    /// 格式化常驻内存 千字节入 1 GB 以内保留一位小数 超过用 GB 两位小数
    static func memory(_ kb: Int?) -> String {
        guard let kb else { return "" }
        if kb <= 0 { return "0 MB" }
        if kb < 1024 * 1024 {
            let mb = Double(kb) / 1024
            return String(format: "%.1f MB", mb)
        }
        let gb = Double(kb) / 1024 / 1024
        return String(format: "%.2f GB", gb)
    }

    /// 格式化已运行时长 零值单位省略 不足一分钟显示秒 不足一小时显示分 不足一天显示小时与分 更久显示天与小时
    /// 数字走 String(localized) 的整数占位 不经 SwiftUI 插值 避免区域设置加千分位
    static func duration(_ seconds: Int?) -> String {
        guard let seconds, seconds >= 0 else { return "" }
        if seconds < 60 { return String(localized: "\(String(seconds)) 秒") }
        if seconds < 3600 { return String(localized: "\(String(seconds / 60)) 分") }
        if seconds < 86400 {
            let text = String(localized: "\(String(seconds / 3600)) 小时")
            let minutes = seconds % 3600 / 60
            return minutes > 0 ? text + " " + String(localized: "\(String(minutes)) 分") : text
        }
        let text = String(localized: "\(String(seconds / 86400)) 天")
        let hours = seconds % 86400 / 3600
        return hours > 0 ? text + " " + String(localized: "\(String(hours)) 小时") : text
    }

    /// 格式化相对时间 用于状态栏与过时横幅
    static func ago(_ date: Date, now: Date) -> String {
        let seconds = Int(now.timeIntervalSince(date))
        if seconds < 5 { return String(localized: "刚刚") }
        if seconds < 60 { return String(localized: "\(String(seconds)) 秒前") }
        if seconds < 3600 { return String(localized: "\(String(seconds / 60)) 分前") }
        if seconds < 86400 { return String(localized: "\(String(seconds / 3600)) 小时前") }
        return String(localized: "\(String(seconds / 86400)) 天前")
    }

    /// 端口列表转展示文本 分隔符随语言
    static func ports(_ list: [Int]) -> String {
        list.map(String.init).joined(separator: String(localized: "、"))
    }

    /// 路径展示层省略 不超过 42 个字符完整显示 更长保留首段与末尾若干段 末段本身超长时截断末段
    static func shortPath(_ path: String?) -> String {
        guard let path, !path.isEmpty else { return "—" }
        var full = path
        if full.hasPrefix(home) {
            full = "~" + full.dropFirst(home.count)
        }
        if full.count <= pathLimit { return full }
        let absolute = full.hasPrefix("/")
        let parts = full.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        // 绝对路径按斜杠切分后首段是空串 首段要取下标 1 并补回前导斜杠
        let head = absolute ? "/" + (parts.count > 1 ? parts[1] : "") : parts[0]
        let tail = absolute ? parts.dropFirst(2) : parts.dropFirst(1)
        let tailList = Array(tail)
        var best = full
        // 从保留三段开始回退 直到不超过限制
        for count in (0...min(3, tailList.count)).reversed() where count > 0 {
            best = head + "/…/" + tailList.suffix(count).joined(separator: "/")
            if best.count <= pathLimit { return best }
        }
        best = head + "/…"
        // 末段本身超长时截断末段并保留开头 完整路径放在悬停提示里
        if best.count > pathLimit {
            best = String(best.prefix(pathLimit - 1)) + "…"
        }
        return best
    }
}

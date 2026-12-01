import Foundation

/// 协议筛选值 原始值用于持久化
enum ProtoFilter: String, Hashable {
    case all
    case tcp
    case udp

    /// 菜单展示标题
    var label: String {
        switch self {
        case .all: return String(localized: "所有协议")
        case .tcp: return String(localized: "仅 TCP")
        case .udp: return String(localized: "仅 UDP")
        }
    }
}

/// 属主筛选值 原始值用于持久化
enum OwnerFilter: String, Hashable {
    case all
    case mine
    case root

    /// 菜单展示标题
    var label: String {
        switch self {
        case .all: return String(localized: "所有用户")
        case .mine: return String(localized: "本用户")
        case .root: return String(localized: "仅 root")
        }
    }
}

/// 排序键 无值行始终排在末尾
enum SortKey: String {
    case port
    case pid
    case rss
    case up

    /// 列标题
    var label: String {
        switch self {
        case .port: return String(localized: "端口")
        case .pid: return "PID"
        case .rss: return String(localized: "内存")
        case .up: return String(localized: "已运行")
        }
    }
}

/// 进程属主类型
enum OwnerKind: Hashable {
    case currentUser
    case root
    case other

    /// root 进程需要提权终止
    var isRoot: Bool { self == .root }

    /// 是否本用户进程
    var isMine: Bool { self == .currentUser }
}

/// 进程记录 名称 路径 属主 启动时刻 内存 唯一标识
struct ProcessRecord: Hashable {

    /// 进程编号
    var pid: Int = 0

    /// 展示名 可执行文件名或应用显示名
    var name: String = ""

    /// 图标类型 app 为应用包 cli 为命令行
    var kind: String = "cli"

    /// 可执行文件完整路径
    var exe: String?

    /// 有效用户编号
    var uid: Int = 0

    /// 绝对启动时刻
    var start: Date?

    /// 常驻内存 单位千字节
    var rssKB: Int?

    /// 内存足迹 单位字节 仅本用户进程可读
    var footprintBytes: Int?

    /// 唯一标识 由 PID 与启动时刻组合 覆盖 PID 复用
    var uniqKey: String?

    /// 进程是否已退出
    var exited: Bool = false
}

/// 端口行 一行对应一个协议 一个端口 与一个进程
struct PortRow: Identifiable, Hashable {

    /// 行键 协议 端口 PID 三元组
    var id: String = ""

    /// 协议 TCP 或 UDP
    var proto: String = "TCP"

    /// 端口号
    var port: Int = 0

    /// 进程编号
    var pid: Int = 0

    /// 进程记录 进程已退出时为空
    var process: ProcessRecord?

    /// 进程是否已退出
    var exited: Bool { process?.exited ?? true }

    /// 本轮刷新新出现的行
    var isNew: Bool = false

    /// 本地地址展示文本 形如 星号冒号端口 或 点分地址冒号端口
    var addr: String = ""

    /// 是否同时监听 IPv4 与 IPv6
    var v46: Bool = false

    /// 地址族展示文本
    var families: String = "IPv4"

    /// 排序用的常驻内存 无值行排末尾
    var sortRSS: Int? { process?.rssKB }

    /// 排序用的启动时刻 无值行排末尾
    var sortStart: Date? { process?.start }

    /// 表格表头排序用的非可选哨兵 无值取极小值 实际排序仍由模型处理
    var sortRSSValue: Int { sortRSS ?? Int.min }

    /// 表格表头排序用的非可选哨兵 无值取最早时刻
    var sortStartValue: Date { sortStart ?? .distantPast }

    /// 生成行键
    static func key(proto: String, port: Int, pid: Int) -> String {
        "\(proto)-\(port)-\(pid)"
    }
}

/// 一次采集得到的不可变快照
struct Snapshot: Hashable {

    /// 全部端口行
    var rows: [PortRow] = []

    /// 采集完成时刻
    var takenAt: Date = Date()
}

/// 通知类型 对应图标与配色
enum NoticeKind {
    case ok
    case warn
    case error
    case info

    /// 系统图标名
    var symbol: String {
        switch self {
        case .ok: return "checkmark.circle"
        case .warn: return "exclamationmark.triangle"
        case .error: return "xmark.circle"
        case .info: return "info.circle"
        }
    }
}

/// 一条通知 标题是结论 正文是细节
struct NoticeData: Identifiable, Equatable {

    /// 通知标识
    var id: UUID = UUID()

    /// 通知类型
    var kind: NoticeKind = .info

    /// 通知正文
    var text: String = ""

    /// 行动建议 单独一行显示 无则不显示
    var advice: String?
}

/// 全局热键组合 虚拟键码加修饰键 修饰键存 AppKit 的原始值 领域层不依赖 AppKit 故用整数
struct HotKeyCombo: Equatable, Codable {

    /// 虚拟键码 AppKit 与 Carbon 通用
    var keyCode: UInt16 = 0

    /// 修饰键原始值 只保留 command option control shift 四位
    var modifiers: Int = 0
}

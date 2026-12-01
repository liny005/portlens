import os

/// 日志统一入口 子系统固定 分类按模块划分
enum LogFactory {

    /// 数据采集层日志
    static let collect = Logger(subsystem: "com.portlens.PortLens", category: "collect")

    /// 终止流程日志
    static let kill = Logger(subsystem: "com.portlens.PortLens", category: "kill")

    /// 应用生命周期日志
    static let app = Logger(subsystem: "com.portlens.PortLens", category: "app")

    /// 刷新调度日志
    static let refresh = Logger(subsystem: "com.portlens.PortLens", category: "refresh")
}

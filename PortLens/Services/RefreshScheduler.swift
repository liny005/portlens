import Foundation

/// 刷新调度器 主线程每秒检查一次 门控与间隔满足才触发采集
final class RefreshScheduler {

    /// 门控闭包 返回真才允许采集 例如小窗口打开或主窗口可见
    var gate: () -> Bool = { false }

    /// 触发闭包 由外部执行真正的采集
    var fire: () -> Void = {}

    /// 刷新间隔秒 手动模式为零 表示不自动采集
    var interval: TimeInterval = 2

    /// 上次采集时刻
    private var last: Date = .distantPast

    /// 定时器 弱引用避免循环
    private var timer: Timer?

    /// 启动调度 每秒检查一次门控与间隔
    func start() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    /// 立即按门控判断并采集 用于重新可见或手动刷新
    func fireNow() {
        last = Date()
        fire()
    }

    /// 重置计时起点 手动刷新后自动刷新顺延
    func reset() {
        last = Date()
    }

    /// 每秒检查 门控关闭时不动 间隔未到不动
    private func tick() {
        guard interval > 0 else { return }
        guard gate() else { return }
        guard Date().timeIntervalSince(last) >= interval else { return }
        last = Date()
        fire()
    }
}

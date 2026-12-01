import AppKit

/// 终止确认对话框 默认按钮始终是取消
enum ConfirmDialogs {

    /// 弹出终止确认框 root 进程追加警示与复核说明 以键窗口为宿主居中
    @MainActor
    static func confirmKill(_ row: PortRow, ports: [Int]) -> Bool {
        let alert = NSAlert()
        let name = row.process?.name ?? String(localized: "进程")
        let portText = Format.ports(ports)
        if row.process?.uid == 0 {
            alert.messageText = String(localized: "终止 root 进程 \(name)？")
            alert.informativeText = String(localized: "需要管理员密码，可能影响系统服务。端口 \(portText) 会被释放。端口归属无法复核，仅按 PID 唯一标识校验。")
            alert.alertStyle = .warning
        } else {
            alert.messageText = String(localized: "终止 \(name)（PID \(String(row.pid))）？")
            alert.informativeText = String(localized: "端口 \(portText) 会被释放。")
            alert.alertStyle = .informational
        }
        alert.addButton(withTitle: String(localized: "取消"))
        alert.addButton(withTitle: row.process?.uid == 0 ? String(localized: "终止…") : String(localized: "终止"))
        if alert.buttons.count > 1 {
            alert.buttons[1].hasDestructiveAction = true
        }
        return alert.runModal() == .alertSecondButtonReturn
    }

    /// 弹出强制终止确认框 说明后果不可撤销
    @MainActor
    static func confirmForce(_ row: PortRow) -> Bool {
        let alert = NSAlert()
        let name = row.process?.name ?? String(localized: "进程")
        alert.messageText = String(localized: "强制终止 \(name)（PID \(String(row.pid))）？")
        alert.informativeText = String(localized: "未保存的数据会丢失，此操作不可撤销。")
        alert.alertStyle = .warning
        alert.addButton(withTitle: String(localized: "取消"))
        alert.addButton(withTitle: String(localized: "强制终止"))
        if alert.buttons.count > 1 {
            alert.buttons[1].hasDestructiveAction = true
        }
        return alert.runModal() == .alertSecondButtonReturn
    }

    /// 弹出未响应提示框 征询是否强制终止
    @MainActor
    static func confirmTimeout(_ row: PortRow) -> Bool {
        let alert = NSAlert()
        let name = row.process?.name ?? String(localized: "进程")
        alert.messageText = String(localized: "\(name)（PID \(String(row.pid))）在 3 秒内没有退出。")
        alert.informativeText = String(localized: "可以强制终止。未保存的数据会丢失，此操作不可撤销。")
        alert.alertStyle = .warning
        alert.addButton(withTitle: String(localized: "取消"))
        alert.addButton(withTitle: String(localized: "强制终止"))
        if alert.buttons.count > 1 {
            alert.buttons[1].hasDestructiveAction = true
        }
        return alert.runModal() == .alertSecondButtonReturn
    }
}

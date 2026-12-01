import SwiftUI

/// 行右键菜单 主窗口表格与小窗口共用 拷贝类在前 动作类在后 已退出行编号不可信 不提供编号与终止
@MainActor
struct RowContextMenu: View {

    /// 目标行
    let row: PortRow

    /// 共享视图模型
    @Environment(AppModel.self) private var model

    /// 菜单项 带数字的标题先本地化成字符串再按原样显示 避免区域设置把端口与编号格式成千分位
    var body: some View {
        copyPortButton
        if !row.exited {
            copyPIDButton
        }
        copyLsofButton
        if !row.exited {
            copyKillButton
        }
        Divider()
        openButton
    }

    /// 拷贝端口号
    private var copyPortButton: some View {
        Button {
            model.copyToClipboard("\(row.port)", notice: String(localized: "已拷贝端口。"))
        } label: {
            Text(String(localized: "拷贝端口 \(String(row.port))"))
        }
    }

    /// 拷贝进程编号
    private var copyPIDButton: some View {
        Button {
            model.copyToClipboard("\(row.pid)", notice: String(localized: "已拷贝 PID。"))
        } label: {
            Text(String(localized: "拷贝 PID \(String(row.pid))"))
        }
    }

    /// 拷贝按端口查占用者的 lsof 命令
    private var copyLsofButton: some View {
        Button {
            model.copyToClipboard(model.lsofCommand(row), notice: String(localized: "已拷贝 lsof 命令。"))
        } label: {
            Text("拷贝 lsof 命令")
        }
    }

    /// 拷贝 kill 命令 与详情面板按钮同一实现
    private var copyKillButton: some View {
        Button {
            model.copyKillCommand(row)
        } label: {
            Text("拷贝 kill 命令")
        }
    }

    /// 在默认浏览器中打开本地端口
    private var openButton: some View {
        Button {
            model.openInBrowser(row)
        } label: {
            Text("在浏览器中打开")
        }
    }
}

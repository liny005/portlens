import AppKit
import SwiftUI

/// 菜单栏小窗口 头部 搜索 吸顶表头 列表 底部
@MainActor
struct MenuBarPanelView: View {

    /// 共享视图模型
    @Environment(AppModel.self) private var model

    /// 小窗口布局 自上而下 头部 搜索 列表 底部 方向键移动选中 确认时叠加弹层
    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                header
                PanelSearchField()
                list
                footer
            }
            if let row = model.panelConfirmRow {
                PanelConfirmOverlay(
                    row: row,
                    force: model.panelConfirmForce,
                    ports: model.portsOf(pid: row.pid),
                    onConfirm: {
                        model.panelConfirmDialog()
                    },
                    onCancel: {
                        model.panelCancelDialog()
                    })
            }
        }
        .background(Color(NSColor.controlBackgroundColor))
        .onExitCommand {
            model.exitCommandFromPanel()
        }
        .onMoveCommand { direction in
            model.moveSelection(direction)
        }
    }

    /// 头部 标题 统计 刷新 打开主窗口
    private var header: some View {
        HStack(spacing: 8) {
            Text("PortLens")
                .font(.system(size: 13, weight: .semibold))
            Text(model.panelSummaryText)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer()
            settingsButton
            Button {
                model.refreshNow()
            } label: {
                Group {
                    if model.collecting {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .frame(width: 22, height: 22)
            }
            .buttonStyle(.borderless)
            .disabled(model.collecting)
            .help("刷新 ⌘R")
            Button("打开主窗口") {
                model.openMain(selecting: model.selectedKey)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            Button("退出") {
                NSApp.terminate(nil)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .tint(Color(hex: 0xD70015))
            .help("退出 PortLens ⌘Q")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    /// 头部设置按钮 打开独立设置窗口
    private var settingsButton: some View {
        Button {
            model.openSettings()
        } label: {
            Image(systemName: "gearshape")
                .font(.system(size: 13))
                .frame(width: 22, height: 22)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .help("设置 ⌘,")
    }

    /// 列表 吸顶表头 超出滚动 选中变化时滚动到选中行
    private var list: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                    Section {
                        rows
                    } header: {
                        PanelHeaderRow()
                    }
                }
            }
            .frame(maxHeight: 338)
            .overlay(alignment: .top) {
                Divider()
            }
            .onChange(of: model.selectedKey) { _, key in
                guard let key else { return }
                proxy.scrollTo(key)
            }
        }
    }

    /// 行区域 空状态或数据行
    @ViewBuilder
    private var rows: some View {
        let visible = model.panelRows
        if visible.isEmpty {
            VStack(spacing: 8) {
                Text(model.rows.isEmpty
                     ? "没有正在监听的端口。"
                     : "没有匹配“\(model.panelView.query)”的结果。")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                if !model.rows.isEmpty {
                    Button("清除搜索") {
                        model.panelView.query = ""
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
        } else {
            ForEach(visible) { row in
                PanelRowView(row: row)
            }
        }
    }

    /// 底部 提示文字或终止结果 6 秒后恢复 通知期间占满整行高度随内容自适应
    private var footer: some View {
        Group {
            if let notice = model.panelNotice {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: notice.kind.symbol)
                        .font(.system(size: 12))
                        .foregroundStyle(noticeColor(notice.kind))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(notice.text)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                        if let advice = notice.advice {
                            Text(advice)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 0)
                }
            } else {
                HStack {
                    Text(model.panelIsFiltered
                         ? "匹配 \(model.panelRows.count) 行"
                         : "双击某一行可在主窗口中查看")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text("刚刚更新")
                        .font(.system(size: 12))
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(minHeight: 34, alignment: .top)
    }

    /// 通知图标配色 成功绿 警示橙 错误红 信息灰
    private func noticeColor(_ kind: NoticeKind) -> Color {
        switch kind {
        case .ok: return Color(hex: 0x1D7F3A)
        case .warn: return Color(hex: 0xB35C00)
        case .error: return Color(hex: 0xD70015)
        default: return .secondary
        }
    }
}

/// 小窗口搜索框 打开即聚焦 Esc 先清空再关窗
@MainActor
struct PanelSearchField: View {

    /// 共享视图模型
    @Environment(AppModel.self) private var model

    /// 输入焦点
    @FocusState private var focused: Bool

    /// 输入框本体
    var body: some View {
        @Bindable var model = model
        return HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12))
                .foregroundStyle(.tertiary)
            TextField("搜索端口或进程名", text: $model.panelView.query)
                .textFieldStyle(.plain)
                .focused($focused)
            if !model.panelView.query.isEmpty {
                Button {
                    model.panelView.query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(.tertiary)
                }
                .buttonStyle(.borderless)
            }
        }
        .padding(.horizontal, 8)
        .frame(height: 26)
        .background(Color(NSColor.quaternaryLabelColor).opacity(0.25), in: RoundedRectangle(cornerRadius: 6))
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
        .onChange(of: model.panelFocusToken) { _, _ in
            focused = true
        }
        .onAppear {
            focused = true
        }
    }
}

/// 吸顶表头 五列与行逐列同宽同对齐 数字列不本地化避免千分位小数点
@MainActor
struct PanelHeaderRow: View {

    /// 表头行
    var body: some View {
        HStack(spacing: 5) {
            Text("端口").frame(width: 42, alignment: .leading)
            Text("协议").frame(width: 28, alignment: .leading)
            Text("进程").frame(maxWidth: .infinity, alignment: .leading)
            Text("PID").frame(width: 54, alignment: .leading)
            Text("操作").frame(width: 56, alignment: .center)
        }
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 14)
        .frame(height: 26)
        .background(Color(NSColor.controlBackgroundColor))
        .overlay(alignment: .bottom) {
            Divider()
        }
    }
}

/// 小窗口行 单击选中 双击跳转 终止按钮是真实列 各行同宽同位置
@MainActor
struct PanelRowView: View {

    /// 行数据
    let row: PortRow

    /// 共享视图模型
    @Environment(AppModel.self) private var model

    /// 悬停状态
    @State private var hovered = false

    /// 行内容 单击由 Button 承载 立即响应不等待双击判定 双击用并行手势跳转 终止按钮独占末列
    var body: some View {
        HStack(spacing: 5) {
            Button {
                model.selectFromPanel(row)
            } label: {
                HStack(spacing: 5) {
                    HStack(spacing: 4) {
                        Text(verbatim: "\(row.port)")
                            .monospacedDigit()
                            .fontWeight(.medium)
                        if row.isNew {
                            Circle()
                                .fill(Color(hex: 0x0066CC))
                                .frame(width: 5, height: 5)
                        }
                    }
                    .frame(width: 42, alignment: .leading)
                    Text(row.proto)
                        .frame(width: 28, alignment: .leading)
                    nameCell
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(verbatim: row.exited ? "" : "\(row.pid)")
                        .monospacedDigit()
                        .frame(width: 54, alignment: .leading)
                }
                .font(.system(size: 12))
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .simultaneousGesture(
                TapGesture(count: 2).onEnded {
                    model.openMain(selecting: row.id)
                }
            )
            killCell
                .frame(width: 56, alignment: .center)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 32)
        .background(rowBackground)
        .foregroundStyle(rowForeground)
        .onHover { hovering in
            hovered = hovering
        }
    }

    /// 终止单元格 独占末列 宽度固定 终止中显示进度 退出行留空
    @ViewBuilder
    private var killCell: some View {
        if model.panelBusyKey == row.id {
            Text("终止中")
                .font(.system(size: 11))
                .foregroundStyle(model.selectedKey == row.id ? .white : .secondary)
        } else if !row.exited {
            Button {
                model.panelRequestKill(row)
            } label: {
                Text("终止")
            }
            .buttonStyle(KillButtonStyle(onAccent: model.selectedKey == row.id))
            .help(row.process?.uid == 0 ? "终止进程 需要管理员密码" : "终止进程")
        }
    }

    /// 进程名单元格 退出写明不可信 root 带锁形图标
    private var nameCell: some View {
        Group {
            if let process = row.process, !row.exited {
                HStack(spacing: 6) {
                    Image(nsImage: ProcessStoreIconCache.shared.icon(for: process))
                        .frame(width: 14, height: 14)
                    Text(process.name)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .help(process.name)
                    if process.uid == 0 {
                        Image(systemName: "lock")
                            .font(.system(size: 11))
                            .help("root 进程")
                    }
                }
            } else {
                Text("进程已退出")
                    .help("PID 来自 socket 创建者 已不可信")
            }
        }
    }

    /// 行背景 选中蓝底 悬停浅灰
    private var rowBackground: Color {
        if model.selectedKey == row.id {
            return Color(hex: 0x0066CC)
        }
        if hovered {
            return Color(NSColor.quaternaryLabelColor).opacity(0.25)
        }
        return .clear
    }

    /// 行前景 选中白字 退出灰显
    private var rowForeground: Color {
        if model.selectedKey == row.id {
            return .white
        }
        return row.exited ? .secondary : .primary
    }
}

/// 小窗口内的确认弹层 遮罩加居中卡片 默认焦点在取消
@MainActor
struct PanelConfirmOverlay: View {

    /// 待确认的行
    let row: PortRow

    /// 是否为强制终止
    let force: Bool

    /// 会被释放的端口列表
    let ports: [Int]

    /// 确认回调
    let onConfirm: () -> Void

    /// 取消回调
    let onCancel: () -> Void

    /// 取消按钮焦点
    @FocusState private var cancelFocused: Bool

    /// 弹层本体 遮罩加卡片
    var body: some View {
        ZStack {
            Color.black.opacity(0.28)
                .onTapGesture(perform: onCancel)
            card
        }
        .transition(.opacity)
        .animation(.easeInOut(duration: 0.15), value: row.id)
    }

    /// 确认卡片 图标 文案 按钮
    private var card: some View {
        VStack(spacing: 12) {
            Image(systemName: isWarning ? "exclamationmark.triangle" : "info.circle")
                .font(.system(size: 26))
                .foregroundStyle(isWarning ? Color(hex: 0xB35C00) : .secondary)
            Text(message)
                .font(.system(size: 13))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button("取消", action: onCancel)
                    .focused($cancelFocused)
                    .buttonStyle(.borderedProminent)
                Button(confirmTitle, action: onConfirm)
                    .buttonStyle(.bordered)
                    .tint(Color(hex: 0xD70015))
            }
        }
        .padding(18)
        .frame(maxWidth: 320)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .shadow(color: .black.opacity(0.18), radius: 10, y: 3)
        .padding(20)
        .onAppear {
            cancelFocused = true
        }
    }

    /// 是否警示样式 强制与 root 用警示
    private var isWarning: Bool {
        force || row.process?.uid == 0
    }

    /// 确认按钮文案 root 提示需要密码 强制写明不可撤销
    private var confirmTitle: String {
        if force { return "强制终止" }
        return row.process?.uid == 0 ? "终止…" : "终止"
    }

    /// 确认文案 与主窗口弹窗一致
    private var message: String {
        let name = row.process?.name ?? "进程"
        let portText = Format.ports(ports)
        if force {
            return "强制终止 \(name)（PID \(row.pid)）？未保存的数据会丢失，此操作不可撤销。"
        }
        if row.process?.uid == 0 {
            return "终止 root 进程 \(name)？需要管理员密码，可能影响系统服务。端口 \(portText) 会被释放。端口归属无法复核，仅按 PID 唯一标识校验。"
        }
        return "终止 \(name)（PID \(row.pid)）？端口 \(portText) 会被释放。"
    }
}

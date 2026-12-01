import SwiftUI

/// 主窗口 工具栏 内容区 状态栏 通知浮层
@MainActor
struct MainWindowView: View {

    /// 共享视图模型
    @Environment(AppModel.self) private var model

    /// 搜索框焦点
    @FocusState private var searchFocused: Bool

    /// 窗口整体布局 自上而下 工具栏 内容区 状态栏
    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider()
            contentArea
            Divider()
            statusBar
        }
        .frame(minWidth: 1000, minHeight: 560)
        .ignoresSafeArea(.container, edges: .top)
        .background(Color(NSColor.controlBackgroundColor))
        .overlay(alignment: .bottomTrailing) { ToastRegion() }
        .onExitCommand { model.exitCommandFromMain() }
        .onChange(of: model.mainFocusToken) { _, _ in
            searchFocused = true
        }
    }

    /// 工具栏 活动监视器样式 标题统计在左 图标与分段按钮居中 搜索框靠右
    private var toolbar: some View {
        HStack(spacing: 16) {
            Color.clear.frame(width: 64)
            titleBlock
            Spacer()
            refreshButton
            filterMenus
            Spacer()
            SearchFieldView()
                .frame(width: 300)
        }
        .padding(.horizontal, 12)
        .frame(height: 52)
    }

    /// 标题块 名称加统计副标题
    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("PortLens")
                .font(.system(size: 14, weight: .semibold))
            Text(model.summaryText)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .help(model.summaryText)
    }

    /// 内容区 左侧表格或状态页 右侧详情面板
    private var contentArea: some View {
        ZStack(alignment: .top) {
            HStack(spacing: 0) {
                mainArea
                DetailPanelView()
            }
            if model.staleText != nil {
                staleBanner
            }
        }
    }

    /// 左侧区域 按状态选择 表格或状态页
    @ViewBuilder
    private var mainArea: some View {
        if model.firstLoad && model.rows.isEmpty && model.loadError == nil {
            LoadingPane()
        } else if model.loadError != nil && model.rows.isEmpty {
            ErrorPane()
        } else if model.viewRows.isEmpty && model.rows.isEmpty {
            EmptyPane()
        } else if model.viewRows.isEmpty {
            NoResultsPane()
        } else {
            PortTable()
        }
    }

    /// 过时横幅 采集失败且仍有旧数据时在表格顶部提示
    private var staleBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(Color(hex: 0xB35C00))
            Text(model.staleText ?? "")
                .font(.system(size: 12))
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color(hex: 0xB35C00).opacity(0.1))
    }

    /// 协议与用户筛选 分段按钮组
    private var filterMenus: some View {
        @Bindable var model = model
        return HStack(spacing: 10) {
            Picker("协议", selection: $model.mainView.protoFilter) {
                Text("所有").tag(ProtoFilter.all)
                Text("TCP").tag(ProtoFilter.tcp)
                Text("UDP").tag(ProtoFilter.udp)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 150)
            Picker("用户", selection: $model.mainView.ownerFilter) {
                Text("所有").tag(OwnerFilter.all)
                Text("本用户").tag(OwnerFilter.mine)
                Text("仅 root").tag(OwnerFilter.root)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 200)
        }
    }

    /// 刷新按钮 圆形描边图标 采集中显示进度
    private var refreshButton: some View {
        Button {
            model.refreshNow()
        } label: {
            Group {
                if model.collecting {
                    ProgressView()
                        .controlSize(.small)
                        .frame(width: 28, height: 28)
                } else {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .medium))
                        .frame(width: 28, height: 28)
                        .background(
                            Circle().stroke(Color.primary.opacity(0.15), lineWidth: 1))
                }
            }
            .contentShape(Circle())
        }
        .buttonStyle(.borderless)
        .disabled(model.collecting)
        .help("刷新 ⌘R")
    }

    /// 状态栏 右侧刷新状态 统计已上移标题副标题
    private var statusBar: some View {
        HStack {
            Spacer()
            Text(model.refreshText)
        }
        .font(.system(size: 12))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .frame(height: 26)
    }
}

/// 搜索框 图标 输入 清除 Esc 清空
@MainActor
struct SearchFieldView: View {

    /// 共享视图模型
    @Environment(AppModel.self) private var model

    /// 输入焦点
    @FocusState private var focused: Bool

    /// 外层聚焦令牌变化时聚焦自身
    var body: some View {
        @Bindable var model = model
        return HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12))
                .foregroundStyle(.tertiary)
            TextField("搜索端口、进程名或 PID", text: $model.mainView.query)
                .textFieldStyle(.plain)
                .focused($focused)
            if !model.mainView.query.isEmpty {
                Button {
                    model.mainView.query = ""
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
        .onExitCommand {
            if model.mainView.query.isEmpty {
                model.exitCommandFromMain()
            } else {
                model.mainView.query = ""
            }
        }
        .onChange(of: model.mainFocusToken) { _, _ in
            focused = true
        }
    }
}

/// 设计文档配色 原型十六进制色
extension Color {

    /// 按十六进制构造颜色
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255)
    }
}

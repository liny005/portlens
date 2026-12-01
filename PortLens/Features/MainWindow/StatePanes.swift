import SwiftUI

/// 首次加载页 仅首次启动与手动重试时出现 常规定时刷新不显示进度
@MainActor
struct LoadingPane: View {

    /// 转圈与说明
    var body: some View {
        VStack(spacing: 12) {
            ProgressView()
                .controlSize(.large)
            Text("正在读取端口与进程…")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// 空列表页 说明当前范围 存在筛选时提供清除
@MainActor
struct EmptyPane: View {

    /// 共享视图模型
    @Environment(AppModel.self) private var model

    /// 图标 说明 操作
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "circle.slash")
                .font(.system(size: 32))
                .foregroundStyle(.tertiary)
            Text("没有正在监听的端口。")
                .font(.system(size: 14, weight: .medium))
            Text("当前范围：\(model.mainView.protoFilter.label) · \(model.mainView.ownerFilter.label)")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                if model.isFiltered {
                    Button("清除筛选") {
                        model.clearFilters()
                    }
                    .buttonStyle(.borderedProminent)
                }
                Button("刷新") {
                    model.refreshNow()
                }
                .buttonStyle(.bordered)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// 搜索无结果页 回显搜索词 主按钮为清除搜索
@MainActor
struct NoResultsPane: View {

    /// 共享视图模型
    @Environment(AppModel.self) private var model

    /// 图标 回显 语法示例 操作
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 32))
                .foregroundStyle(.tertiary)
            Text("没有匹配“\(model.mainView.query)”的结果。")
                .font(.system(size: 14, weight: .medium))
            Text("自由文本同时匹配端口号、进程名与 PID。键值限定 port: pid: name:，范围写作 8000-9000。")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Button("清除搜索") {
                model.mainView.query = ""
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// 采集失败页 首次加载失败时展示 原因与重试
@MainActor
struct ErrorPane: View {

    /// 共享视图模型
    @Environment(AppModel.self) private var model

    /// 图标 原因 重试
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 32))
                .foregroundStyle(Color(hex: 0xB35C00))
            Text("读取端口失败")
                .font(.system(size: 14, weight: .medium))
            Text(model.loadError ?? "")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Button("重试") {
                model.loadError = nil
                model.refreshNow()
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// 右下角通知浮层 6 秒自动消失 悬停暂停
@MainActor
struct ToastRegion: View {

    /// 共享视图模型
    @Environment(AppModel.self) private var model

    /// 通知本体 按类型着色
    var body: some View {
        Group {
            if let notice = model.notice {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: notice.kind.symbol)
                        .foregroundStyle(color(notice.kind))
                        .padding(.top, 1)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(notice.text)
                            .font(.system(size: 12, weight: .medium))
                            .fixedSize(horizontal: false, vertical: true)
                        if let advice = notice.advice {
                            Text(advice)
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Button {
                        model.notice = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .buttonStyle(.borderless)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
                .padding(.trailing, 12)
                .padding(.bottom, 34)
                .onHover { hovering in
                    model.setNoticeHovered(hovering)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.15), value: model.notice)
    }

    /// 通知类型配色 成功 绿 警告 橙 失败 红 信息 灰
    private func color(_ kind: NoticeKind) -> Color {
        switch kind {
        case .ok: return Color(hex: 0x1D7F3A)
        case .warn: return Color(hex: 0xB35C00)
        case .error: return Color(hex: 0xD70015)
        case .info: return .secondary
        }
    }
}

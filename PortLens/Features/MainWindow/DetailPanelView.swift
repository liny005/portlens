import SwiftUI

/// 详情面板 宽 280 分区卡片布局 选中行后展开 展开时主窗口隐藏地址与路径列
@MainActor
struct DetailPanelView: View {

    /// 共享视图模型
    @Environment(AppModel.self) private var model

    /// 绝对时刻格式
    private static let clockFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter
    }()

    /// 面板内容 无选中或收起时占位宽 0
    var body: some View {
        Group {
            if model.inspectorOpen, let row = model.selectedRow {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        header(row)
                        ownerStrip(row)
                        if row.exited {
                            exitedNote(row)
                        } else {
                            listenCard(row)
                            memoryCard(row)
                            timingCard(row)
                            pathCard(row)
                        }
                        actions(row)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(width: 280)
                .background(Color(NSColor.controlBackgroundColor))
            } else {
                Color.clear.frame(width: 0)
            }
        }
    }

    /// 面板头 大图标 名称 编号徽标 关闭按钮
    private func header(_ row: PortRow) -> some View {
        HStack(alignment: .center, spacing: 9) {
            Group {
                if let process = row.process, !row.exited {
                    Image(nsImage: ProcessStoreIconCache.shared.icon(for: process))
                } else {
                    Image(systemName: "questionmark.circle")
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 3) {
                Text(row.process?.name ?? String(localized: "进程已退出"))
                    .font(.system(size: 15, weight: .semibold))
                    .lineLimit(1)
                    .help(row.process?.name ?? "")
                HStack(spacing: 6) {
                    Text(verbatim: "PID \(row.pid)")
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color(NSColor.quaternaryLabelColor).opacity(0.25), in: Capsule())
                    if row.exited {
                        Text("已退出")
                            .font(.system(size: 11, weight: .medium))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color(hex: 0xB35C00).opacity(0.14), in: Capsule())
                            .foregroundStyle(Color(hex: 0xB35C00))
                    }
                }
            }
            Spacer()
            Button {
                model.inspectorOpen = false
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .help("关闭详情")
        }
    }

    /// 属主条 root 进程警示色
    private func ownerStrip(_ row: PortRow) -> some View {
        let isRoot = row.process?.uid == 0
        return HStack(spacing: 6) {
            Image(systemName: isRoot ? "lock.fill" : "person")
                .font(.system(size: 11))
            Text(isRoot ? "root 进程" : "当前用户")
                .font(.system(size: 12, weight: .semibold))
            Spacer()
            if isRoot {
                Text("终止需要管理员密码")
                    .font(.system(size: 11))
            }
        }
        .foregroundStyle(isRoot ? Color(hex: 0xB35C00) : .secondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            (isRoot ? Color(hex: 0xB35C00) : Color(NSColor.quaternaryLabelColor)).opacity(0.12),
            in: RoundedRectangle(cornerRadius: 8))
    }

    /// 监听端口卡 协议徽标 地址放大 地址族说明
    private func listenCard(_ row: PortRow) -> some View {
        sectionCard("监听端口") {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(row.proto)
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color(hex: 0x0066CC).opacity(0.12), in: Capsule())
                        .foregroundStyle(Color(hex: 0x0066CC))
                    Text(verbatim: row.addr)
                        .font(.system(size: 15, weight: .semibold, design: .monospaced))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .help(row.v46 ? String(localized: "同时监听 IPv4 与 IPv6") : row.addr)
                }
                Text(row.families)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// 内存卡 常驻内存与内存足迹同比例对比条
    private func memoryCard(_ row: PortRow) -> some View {
        sectionCard("内存") {
            VStack(alignment: .leading, spacing: 9) {
                let rss = row.process?.rssKB
                let footprint = row.process?.footprintBytes.map { $0 / 1024 }
                let scale = max(rss ?? 0, footprint ?? 0)
                MemoryBar(label: "常驻内存", valueText: Format.memory(rss), ratio: ratio(rss, scale))
                if let footprint {
                    MemoryBar(label: "内存足迹", valueText: Format.memory(footprint), ratio: ratio(footprint, scale))
                } else {
                    Text("内存足迹不可读 其他用户的进程无法读取该口径")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    /// 启动卡 绝对时刻与已运行 键值对排布
    private func timingCard(_ row: PortRow) -> some View {
        sectionCard("启动") {
            VStack(alignment: .leading, spacing: 6) {
                if let start = row.process?.start {
                    keyValue("启动时刻", Self.clockFormatter.string(from: start))
                    keyValue("已运行", Format.duration(Int(model.now.timeIntervalSince(start))), emphasized: true)
                } else {
                    Text("不可读")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    /// 可执行文件卡 完整路径换行显示可选中
    private func pathCard(_ row: PortRow) -> some View {
        sectionCard("可执行文件") {
            Text(row.process?.exe ?? String(localized: "不可读"))
                .font(.system(size: 12, design: .monospaced))
                .textSelection(.enabled)
                .lineLimit(4)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// 已退出行说明 编号不可信 只提供拷贝排查命令
    private func exitedNote(_ row: PortRow) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label {
                Text("进程已退出 PID 来自 socket 创建者 已不可信 不提供终止")
                    .font(.system(size: 12))
            } icon: {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 12))
            }
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            Button("拷贝排查命令") {
                model.copyKillCommand(row)
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(10)
        .background(Color(NSColor.quaternaryLabelColor).opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
    }

    /// 操作区 终止整宽 拷贝与 Finder 各半宽
    private func actions(_ row: PortRow) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if !row.exited {
                Button {
                    model.requestKill(row)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "stop.circle")
                        if row.process?.uid == 0 {
                            Image(systemName: "lock")
                        }
                        Text("终止进程")
                    }
                    .frame(maxWidth: .infinity)
                }
                .controlSize(.large)
                .tint(Color(hex: 0xD70015))
                .disabled(model.killBusyKey != nil)
            }
            HStack(spacing: 8) {
                Button {
                    model.copyKillCommand(row)
                } label: {
                    Text("拷贝命令")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .help("拷贝 kill 命令")
                if row.process?.exe != nil {
                    Button {
                        model.revealInFinder(row)
                    } label: {
                        Text("Finder 显示")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .help("在 Finder 中显示可执行文件")
                }
            }
        }
    }

    /// 分区卡片 小标题加浅底内容区 小标题用本地化键
    private func sectionCard(_ title: LocalizedStringKey, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.tertiary)
                .padding(.leading, 2)
            content()
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(NSColor.quaternaryLabelColor).opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
        }
    }

    /// 键值对行 标签灰值黑 值可选中文本 标签用本地化键
    private func keyValue(_ label: LocalizedStringKey, _ value: String, emphasized: Bool = false) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Spacer()
            Text(verbatim: value)
                .font(.system(size: emphasized ? 13 : 12, weight: emphasized ? .semibold : .regular, design: .monospaced))
                .monospacedDigit()
                .textSelection(.enabled)
        }
    }

    /// 计算比例条占比 无值时为 0
    private func ratio(_ value: Int?, _ scale: Int) -> Double {
        guard let value, scale > 0 else { return 0 }
        return Double(value) / Double(scale)
    }
}

/// 单条内存比例条 标签 数值 背景比例
@MainActor
struct MemoryBar: View {

    /// 标签 本地化键
    var label: LocalizedStringKey

    /// 数值文本
    var valueText: String

    /// 占比 0 到 1
    var ratio: Double

    /// 条形布局
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(label)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(valueText)
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .monospacedDigit()
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color(NSColor.quaternaryLabelColor).opacity(0.25))
                    Capsule()
                        .fill(Color(hex: 0x0066CC).opacity(0.75))
                        .frame(width: max(2, proxy.size.width * ratio))
                }
            }
            .frame(height: 7)
        }
    }
}

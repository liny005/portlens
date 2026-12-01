import AppKit
import SwiftUI

/// 端口表格 八列 单击选中展开详情面板 终止入口在详情面板与快捷键 新行带蓝点 行可右键
@MainActor
struct PortTable: View {

    /// 共享视图模型
    @Environment(AppModel.self) private var model

    /// 表头排序指令 从模型派生 表格重建后指示器与数据保持一致
    private var sortOrder: Binding<[KeyPathComparator<PortRow>]> {
        Binding(
            get: {
                let order: SortOrder = model.sortAscending ? .forward : .reverse
                switch model.sortKey {
                case .port: return [KeyPathComparator(\PortRow.port, order: order)]
                case .pid: return [KeyPathComparator(\PortRow.pid, order: order)]
                case .rss: return [KeyPathComparator(\PortRow.sortRSSValue, order: order)]
                case .up: return [KeyPathComparator(\PortRow.sortStartValue, order: order)]
                }
            },
            set: { applySort($0) })
    }

    /// 单选绑定 两处窗口共用同一个选中行
    private var selection: Binding<String?> {
        Binding(
            get: { model.selectedKey },
            set: { model.selectFromTable($0) })
    }

    /// 表格列 详情面板展开时隐藏本地地址与路径列
    var body: some View {
        Table(model.viewRows, selection: selection, sortOrder: sortOrder) {
            TableColumn("端口", value: \.port) { row in portCell(row) }.width(84)
            TableColumn("协议") { row in protoCell(row) }.width(60)
            if !model.inspectorOpen {
                TableColumn("本地地址") { row in addressCell(row) }.width(128)
            }
            TableColumn("进程") { row in processCell(row) }.width(224)
            if !model.inspectorOpen {
                TableColumn("路径") { row in pathCell(row) }
            }
            TableColumn("PID", value: \.pid) { row in pidCell(row) }.width(76)
            TableColumn("内存", value: \.sortRSSValue) { row in memoryCell(row) }.width(90)
            TableColumn("已运行", value: \.sortStartValue) { row in uptimeCell(row) }.width(100)
        }
        // 右键未选中行时表格会先选中它 空集合时退回当前选中行
        .contextMenu(forSelectionType: String.self) { ids in
            if let id = ids.first ?? model.selectedKey,
               let row = model.rows.first(where: { $0.id == id }) {
                RowContextMenu(row: row)
            }
        }
    }

    /// 端口单元格 新行带左缘蓝点
    private func portCell(_ row: PortRow) -> some View {
        HStack(spacing: 6) {
            if row.isNew {
                Circle()
                    .fill(Color(hex: 0x0066CC))
                    .frame(width: 6, height: 6)
            }
            Text(verbatim: "\(row.port)")
                .monospacedDigit()
                .fontWeight(.medium)
                .foregroundStyle(textColor(row))
        }
    }

    /// 协议单元格
    private func protoCell(_ row: PortRow) -> some View {
        Text(row.proto).monospaced().foregroundStyle(textColor(row))
    }

    /// 本地地址单元格 双栈悬停提示
    private func addressCell(_ row: PortRow) -> some View {
        Text(row.addr)
            .font(.system(size: 12, design: .monospaced))
            .foregroundStyle(textColor(row))
            .help(row.v46 ? String(localized: "同时监听 IPv4 与 IPv6") : "")
    }

    /// 进程单元格 图标 名称 属主标记 已退出写明来源不可信
    @ViewBuilder
    private func processCell(_ row: PortRow) -> some View {
        if let process = row.process, !row.exited {
            HStack(spacing: 7) {
                Image(nsImage: ProcessStoreIconCache.shared.icon(for: process))
                    .frame(width: 16, height: 16)
                Text(process.name)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .foregroundStyle(textColor(row))
                    .help(process.name)
                if process.uid == 0 {
                    HStack(spacing: 3) {
                        Image(systemName: "lock")
                            .font(.system(size: 11))
                        Text("root")
                            .font(.system(size: 12))
                    }
                    .foregroundStyle(.secondary)
                    .help("root 进程 终止需要管理员密码")
                }
            }
        } else {
            Text("进程已退出")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .help("PID 来自 socket 创建者 进程已退出 编号不可信")
        }
    }

    /// 路径单元格 展示层省略 悬停与详情面板显示完整
    private func pathCell(_ row: PortRow) -> some View {
        Text(Format.shortPath(row.process?.exe))
            .font(.system(size: 12, design: .monospaced))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.tail)
            .help(row.process?.exe ?? "")
    }

    /// 进程编号单元格
    private func pidCell(_ row: PortRow) -> some View {
        Text(verbatim: "\(row.pid)")
            .monospacedDigit()
            .foregroundStyle(textColor(row))
    }

    /// 内存单元格 统一为常驻内存
    private func memoryCell(_ row: PortRow) -> some View {
        Text(Format.memory(row.process?.rssKB))
            .monospacedDigit()
            .foregroundStyle(textColor(row))
    }

    /// 已运行单元格 进程启动至今 端口实际占用可能更晚
    private func uptimeCell(_ row: PortRow) -> some View {
        Text(durationText(row))
            .monospacedDigit()
            .foregroundStyle(textColor(row))
            .help("进程启动至今 端口实际占用可能更晚")
    }

    /// 已退出行灰显 其余正常
    private func textColor(_ row: PortRow) -> Color {
        row.exited ? .secondary : .primary
    }

    /// 已运行时长文本
    private func durationText(_ row: PortRow) -> String {
        guard let start = row.process?.start else { return "" }
        return Format.duration(Int(model.now.timeIntervalSince(start)))
    }

    /// 应用表头排序指令 映射到模型排序键
    private func applySort(_ order: [KeyPathComparator<PortRow>]) {
        guard let first = order.first else { return }
        let ascending = first.order == .forward
        switch first.keyPath {
        case \PortRow.port:
            model.applySortOrder(.port, ascending: ascending)
        case \PortRow.pid:
            model.applySortOrder(.pid, ascending: ascending)
        case \PortRow.sortRSSValue:
            model.applySortOrder(.rss, ascending: ascending)
        case \PortRow.sortStartValue:
            model.applySortOrder(.up, ascending: ascending)
        default:
            break
        }
    }
}

/// 终止按钮样式 危险色描边圆角 选中行上换白字
struct KillButtonStyle: ButtonStyle {

    /// 是否处于选中蓝底行上
    var onAccent = false

    /// 按下与常态外观
    func makeBody(configuration: Configuration) -> some View {
        let color = onAccent ? Color.white : Color(hex: 0xD70015)
        return configuration.label
            .font(.system(size: 12))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .foregroundStyle(color)
            .background(
                RoundedRectangle(cornerRadius: 5)
                    .stroke(color.opacity(onAccent ? 0.8 : 0.4), lineWidth: 1)
            )
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// 进程图标缓存 单例封装避免表格层直接持有信息库
@MainActor
final class ProcessStoreIconCache {

    /// 单例
    static let shared = ProcessStoreIconCache()

    /// 内部信息库
    private let store = ProcessStore()

    /// 读取进程图标
    func icon(for record: ProcessRecord) -> NSImage {
        store.icon(for: record)
    }

    /// 裁剪图标缓存 进程消失时释放
    func trimIcons(keeping keys: Set<String>) {
        store.trimIcons(keeping: keys)
    }
}

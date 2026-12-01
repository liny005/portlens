import SwiftUI

/// 设置窗口内容 白卡片加分段按钮组 系统设置风格
@MainActor
struct SettingsView: View {

    /// 共享视图模型
    @Environment(AppModel.self) private var model

    /// 是否正在录制全局热键
    @State private var recording = false

    /// 设置内容 刷新 显示 登录项 全局热键四张卡片
    var body: some View {
        VStack(spacing: 14) {
            card {
                VStack(alignment: .leading, spacing: 10) {
                    rowTitle("clock", tint: Color(hex: 0x0066CC), "刷新间隔")
                    Picker("", selection: Binding(
                        get: { model.interval },
                        set: { model.setInterval($0) })) {
                        Text("1 秒").tag(Int?.some(1))
                        Text("2 秒").tag(Int?.some(2))
                        Text("5 秒").tag(Int?.some(5))
                        Text("10 秒").tag(Int?.some(10))
                        Text("手动").tag(Int?.none)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    hint("手动模式下按 ⌘R 采集")
                }
            }
            card {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 7) {
                        Image(systemName: "menubar.arrow.up.rectangle")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color(hex: 0x248A3D))
                            .frame(width: 18)
                        Text("小窗口默认筛选")
                            .font(.system(size: 13, weight: .semibold))
                    }
                    Picker("", selection: Binding(
                        get: { model.defaultProtoFilter },
                        set: { model.setDefaultProtoFilter($0) })) {
                        Text("所有协议").tag(ProtoFilter.all)
                        Text("仅 TCP").tag(ProtoFilter.tcp)
                        Text("仅 UDP").tag(ProtoFilter.udp)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    Picker("", selection: Binding(
                        get: { model.defaultOwnerFilter },
                        set: { model.setDefaultOwnerFilter($0) })) {
                        Text("所有用户").tag(OwnerFilter.all)
                        Text("本用户").tag(OwnerFilter.mine)
                        Text("仅 root").tag(OwnerFilter.root)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    hint("只作用于菜单栏小窗口 改动立即生效并记住 主窗口始终从全部开始 自行筛选")
                }
            }
            card {
                HStack {
                    rowTitle("power", tint: Color(hex: 0xB35C00), "登录后自动启动")
                    Spacer()
                    Toggle("", isOn: Binding(
                        get: { model.launchAtLogin },
                        set: { model.setLaunchAtLogin($0) }))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                }
            }
            card {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        rowTitle("globe", tint: Color(hex: 0x8944AB), "全局热键")
                        Spacer()
                        if recording {
                            Text("请按下新的组合")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                            Button("取消") { recording = false }
                                .controlSize(.small)
                        } else if let combo = model.hotKey {
                            Text(HotKeyText.label(combo))
                                .font(.system(size: 12, weight: .medium, design: .monospaced))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Color(NSColor.quaternaryLabelColor).opacity(0.25), in: RoundedRectangle(cornerRadius: 5))
                            Button("录入") { recording = true }
                                .controlSize(.small)
                            Button("停用") { model.setHotKey(nil) }
                                .controlSize(.small)
                        } else {
                            Text("未启用")
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                            Button("录入") { recording = true }
                                .controlSize(.small)
                        }
                    }
                    // 录制时接管键盘焦点的隐形视图
                    HotKeyRecorder(recording: $recording) { combo in
                        recording = false
                        if let combo {
                            model.setHotKey(combo)
                        }
                    }
                    .frame(width: 0, height: 0)
                    if let error = model.hotKeyError {
                        Text(error)
                            .font(.system(size: 11))
                            .foregroundStyle(Color(hex: 0xD70015))
                    } else {
                        hint("在任何应用里按下即呼出主窗口并聚焦搜索 需包含 ⌘ ⌥ ⌃ 之一 与其他软件重复时无法检测 按下无效就换一组")
                    }
                }
            }
            card {
                VStack(alignment: .leading, spacing: 8) {
                    rowTitle("keyboard", tint: Color(hex: 0x248A3D), "应用内快捷键")
                    ForEach(Array(stride(from: 0, to: Self.shortcutRows.count, by: 2)), id: \.self) { start in
                        HStack(alignment: .top, spacing: 12) {
                            shortcutRow(Self.shortcutRows[start])
                            if start + 1 < Self.shortcutRows.count {
                                shortcutRow(Self.shortcutRows[start + 1])
                            }
                        }
                    }
                    hint("Esc 与方向键在小窗口内生效 Esc 依次取消确认 清空搜索 关闭面板")
                }
            }
        }
        .padding(14)
        .frame(width: 380, alignment: .top)
        .fixedSize(horizontal: false, vertical: true)
        .background(Color(NSColor.windowBackgroundColor))
    }

    /// 卡片容器 白底圆角浮于浅灰窗口背景
    private func card(@ViewBuilder content: () -> some View) -> some View {
        content()
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color(NSColor.controlBackgroundColor)))
    }

    /// 行标题 彩色图标加半粗标题 标题用本地化键 字面量自动查表
    private func rowTitle(_ symbol: String, tint: Color, _ text: LocalizedStringKey) -> some View {
        HStack(spacing: 7) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 18)
            Text(text)
                .font(.system(size: 13, weight: .semibold))
        }
    }

    /// 说明文字 用本地化键
    private func hint(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
    }

    /// 应用内快捷键说明 按键与作用 两两一行 作用文字预先本地化 行内按原样显示
    private static let shortcutRows: [(keys: String, action: String)] = [
        ("⌘ O", String(localized: "打开主窗口")), ("⌘ R", String(localized: "立即刷新")),
        ("⌘ F", String(localized: "聚焦搜索")), ("⌘ ⌫", String(localized: "终止选中进程")),
        ("⌘ ,", String(localized: "打开设置")), ("⌘ Q", String(localized: "退出")),
        ("↑ ↓", String(localized: "小窗口移动选中")), ("Esc", String(localized: "取消 清空 关闭")),
    ]

    /// 快捷键说明的一行 按键胶囊加作用文字
    private func shortcutRow(_ row: (keys: String, action: String)) -> some View {
        HStack(spacing: 6) {
            Text(row.keys)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(Color(NSColor.quaternaryLabelColor).opacity(0.25), in: RoundedRectangle(cornerRadius: 4))
                .frame(width: 48)
            // 英文比中文长 两列布局放不下时逐级缩小字号 直到放得下
            ViewThatFits(in: .horizontal) {
                Text(row.action)
                    .font(.system(size: 12))
                Text(row.action)
                    .font(.system(size: 11))
                Text(row.action)
                    .font(.system(size: 10))
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

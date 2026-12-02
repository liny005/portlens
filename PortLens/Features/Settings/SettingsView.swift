import SwiftUI

/// 设置窗口内容 白卡片加分段按钮组 系统设置风格
@MainActor
struct SettingsView: View {

    /// 共享视图模型
    @Environment(AppModel.self) private var model

    /// 是否正在录制全局热键
    @State private var recording = false

    /// 语言草稿
    @State private var draftLanguage = "system"

    /// 刷新间隔草稿
    @State private var draftInterval: Int? = 2

    /// 小窗口默认协议筛选草稿
    @State private var draftProto: ProtoFilter = .all

    /// 小窗口默认属主筛选草稿
    @State private var draftOwner: OwnerFilter = .all

    /// 登录自启草稿
    @State private var draftLaunch = true

    /// 全局热键草稿 未变 录入新组合 停用
    private enum HotKeyDraft: Equatable {

        /// 未改动
        case unchanged

        /// 录入了新组合
        case set(HotKeyCombo)

        /// 停用
        case cleared
    }

    /// 全局热键草稿
    @State private var draftHotKey: HotKeyDraft = .unchanged

    /// 草稿是否已从模型同步 避免覆盖用户改动
    @State private var synced = false

    /// 热键草稿对应的生效组合
    private var effectiveHotKey: HotKeyCombo? {
        switch draftHotKey {
        case .unchanged: return model.hotKey
        case .set(let combo): return combo
        case .cleared: return nil
        }
    }

    /// 是否有未确认的改动
    private var hasChanges: Bool {
        draftLanguage != model.language
            || draftInterval != model.interval
            || draftProto != model.defaultProtoFilter
            || draftOwner != model.defaultOwnerFilter
            || draftLaunch != model.launchAtLogin
            || effectiveHotKey != model.hotKey
    }

    /// 设置内容 除热键外全部为草稿 底部确认统一提交
    var body: some View {
        VStack(spacing: 14) {
            card {
                VStack(alignment: .leading, spacing: 10) {
                    rowTitle("clock", tint: Color(hex: 0x0066CC), "刷新间隔")
                    Picker("", selection: $draftInterval) {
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
                    Picker("", selection: $draftProto) {
                        Text("所有协议").tag(ProtoFilter.all)
                        Text("仅 TCP").tag(ProtoFilter.tcp)
                        Text("仅 UDP").tag(ProtoFilter.udp)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    Picker("", selection: $draftOwner) {
                        Text("所有用户").tag(OwnerFilter.all)
                        Text("本用户").tag(OwnerFilter.mine)
                        Text("仅 root").tag(OwnerFilter.root)
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    hint("只作用于菜单栏小窗口 主窗口始终从全部开始 自行筛选")
                }
            }
            card {
                VStack(alignment: .leading, spacing: 10) {
                    rowTitle("character.globe", tint: Color(hex: 0x0066CC), "语言")
                    Picker("", selection: $draftLanguage) {
                        Text("跟随系统").tag("system")
                        Text("简体中文").tag("zh-Hans")
                        Text("English").tag("en")
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    hint("点窗口底部的确认后生效")
                }
            }
            card {
                HStack {
                    rowTitle("power", tint: Color(hex: 0xB35C00), "登录后自动启动")
                    Spacer()
                    Toggle("", isOn: $draftLaunch)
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
                        } else {
                            if let combo = effectiveHotKey {
                                Text(HotKeyText.label(combo))
                                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(Color(NSColor.quaternaryLabelColor).opacity(0.25), in: RoundedRectangle(cornerRadius: 5))
                            } else {
                                Text("未启用")
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                            }
                            Button("录入") { recording = true }
                                .controlSize(.small)
                            Button("停用") { draftHotKey = .cleared }
                                .controlSize(.small)
                                .disabled(effectiveHotKey == nil)
                        }
                    }
                    // 用途常显 不依赖下面的小字说明
                    Text("呼出主窗口并聚焦搜索")
                        .font(.system(size: 12))
                    // 录制时接管键盘焦点的隐形视图 录制结果只进草稿
                    HotKeyRecorder(recording: $recording) { combo in
                        recording = false
                        if let combo {
                            draftHotKey = .set(combo)
                        }
                    }
                    .frame(width: 0, height: 0)
                    if let error = model.hotKeyError {
                        Text(error)
                            .font(.system(size: 11))
                            .foregroundStyle(Color(hex: 0xD70015))
                    } else {
                        hint("在任何应用里按下 需包含 ⌘ ⌥ ⌃ 之一 与其他软件重复时无法检测 按下无效就换一组")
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
            // 页面级确认 提交全部草稿 版本号同行居左
            HStack {
                Text(Self.versionText)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("确认", action: applyDrafts)
                    .buttonStyle(.borderedProminent)
                    .disabled(!hasChanges)
            }
        }
        .onAppear {
            guard !synced else { return }
            synced = true
            draftLanguage = model.language
            draftInterval = model.interval
            draftProto = model.defaultProtoFilter
            draftOwner = model.defaultOwnerFilter
            draftLaunch = model.launchAtLogin
        }
        .padding(14)
        .frame(width: 380, alignment: .top)
        .fixedSize(horizontal: false, vertical: true)
        // 根视图注入语言单例的区域 让 Text 字面量按当前语言重解析 读单例同时建立刷新依赖
        .environment(\.locale, L10n.shared.locale)
        .background(Color(NSColor.windowBackgroundColor))
    }

    /// 提交全部草稿 逐项应用到视图模型
    private func applyDrafts() {
        model.setInterval(draftInterval)
        model.setDefaultProtoFilter(draftProto)
        model.setDefaultOwnerFilter(draftOwner)
        model.setLaunchAtLogin(draftLaunch)
        if effectiveHotKey != model.hotKey {
            model.setHotKey(effectiveHotKey)
        }
        if draftLanguage != model.language {
            model.setLanguage(draftLanguage)
        }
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

    /// 页脚版本文本 应用名加版本号 取自应用包信息 读取失败版本为空
    private static let versionText: String = "PortLens \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")"

    /// 应用内快捷键说明 按键与作用 两两一行 作用文字按当前语言即时解析 行内按原样显示
    private static var shortcutRows: [(keys: String, action: String)] {
        [
            ("⌘ O", L10n.shared.tr("打开主窗口")), ("⌘ R", L10n.shared.tr("立即刷新")),
            ("⌘ F", L10n.shared.tr("聚焦搜索")), ("⌘ ⌫", L10n.shared.tr("终止选中进程")),
            ("⌘ ,", L10n.shared.tr("打开设置")), ("⌘ Q", L10n.shared.tr("退出")),
            ("↑ ↓", L10n.shared.tr("小窗口移动选中")), ("Esc", L10n.shared.tr("取消 清空 关闭")),
        ]
    }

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

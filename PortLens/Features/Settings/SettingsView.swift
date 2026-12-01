import SwiftUI

/// 设置窗口内容 白卡片加分段按钮组 系统设置风格
@MainActor
struct SettingsView: View {

    /// 共享视图模型
    @Environment(AppModel.self) private var model

    /// 设置内容 刷新与显示两张卡片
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

    /// 行标题 彩色图标加半粗标题
    private func rowTitle(_ symbol: String, tint: Color, _ text: String) -> some View {
        HStack(spacing: 7) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 18)
            Text(text)
                .font(.system(size: 13, weight: .semibold))
        }
    }

    /// 说明文字
    private func hint(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
    }
}

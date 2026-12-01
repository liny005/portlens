import AppKit
import SwiftUI

/// 主窗口管理器 手工创建 NSWindow 登录启动不弹主窗口
@MainActor
final class WindowManager: NSObject, NSWindowDelegate {

    /// 单例
    static let shared = WindowManager()

    /// 主窗口
    private var window: NSWindow?

    /// 设置窗口
    private var settingsWindow: NSWindow?

    /// 视图模型弱引用
    private weak var model: AppModel?

    /// 待办的搜索框聚焦 全局热键呼出后等窗口成为键窗口再兑现
    private var pendingSearchFocus = false

    /// 绑定视图模型 由应用启动时注入
    func attach(model: AppModel) {
        self.model = model
    }

    /// 显示主窗口 不存在时创建 已关闭时复用 同时收起菜单栏小窗口
    func show(selecting key: String?) {
        guard let model else { return }
        if window == nil {
            create(model: model)
        }
        // 主窗口可见期间程序坞显示图标 其余时间只留菜单栏
        NSApp.setActivationPolicy(.regular)
        model.setMainVisible(true)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        closePanels()
    }

    /// 全局热键呼出 显示主窗口 不改动当前选中 并在成为键窗口后聚焦搜索框
    func showFromHotKey() {
        show(selecting: nil)
        pendingSearchFocus = true
        // 窗口已经是键窗口时不会再收到成为键窗口的通知 直接聚焦
        if window?.isKeyWindow == true {
            focusPendingSearch()
        }
    }

    /// 兑现待办的搜索框聚焦 没有待办则不做任何事
    private func focusPendingSearch() {
        guard pendingSearchFocus else { return }
        pendingSearchFocus = false
        model?.focusMainSearch()
    }

    /// 提前构建主窗口 屏幕外完成首帧布局 首次打开只做显示
    func prepare() {
        guard let model, window == nil else { return }
        create(model: model)
        // 屏幕外显示一帧完成布局与行视图构建 再收起复位 坐标远离所有显示器避免闪现
        window?.setFrameOrigin(NSPoint(x: -30000, y: -30000))
        window?.orderFront(nil)
        window?.orderOut(nil)
        window?.center()
    }

    /// 打开设置窗口 不存在时创建 已存在时前置复用
    func showSettings() {
        guard let model else { return }
        if settingsWindow == nil {
            createSettings(model: model)
        }
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// 收起菜单栏小窗口 主窗口打开或按 Esc 关闭时调用
    func closePanels() {
        for item in NSApp.windows where item !== window && item is NSPanel {
            item.orderOut(nil)
        }
    }

    /// 创建主窗口 无边框标题栏与内容合并为一行
    private func create(model: AppModel) {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1320, height: 780),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false)
        window.identifier = NSUserInterfaceItemIdentifier("PortLensMain")
        window.title = "PortLens"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.minSize = NSSize(width: 1000, height: 560)
        window.isReleasedWhenClosed = false
        window.delegate = self
        // 直接以宿主视图为内容 控制器会把窗口收紧到内容理想尺寸
        window.contentView = NSHostingView(rootView: MainWindowView().environment(model))
        window.center()
        self.window = window
    }

    /// 创建设置窗口 标准标题栏 宽度固定 高度取内容的理想尺寸 直接以宿主视图为内容 避免控制器联动改窗口尺寸
    private func createSettings(model: AppModel) {
        let hostView = NSHostingView(rootView: SettingsView().environment(model))
        // 先给足宽度再求理想高度 否则布局按零宽求解得到错误值
        let height = hostView.fittingSize.height
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 380, height: height),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false)
        window.identifier = NSUserInterfaceItemIdentifier("PortLensSettings")
        window.title = String(localized: "PortLens 设置")
        window.isReleasedWhenClosed = false
        window.contentView = hostView
        window.center()
        self.settingsWindow = window
    }

    /// 窗口关闭时更新可见状态 常驻不退出 程序坞图标随之隐藏
    nonisolated func windowWillClose(_ notification: Notification) {
        Task { @MainActor in
            NSApp.setActivationPolicy(.accessory)
            self.model?.setMainVisible(false)
        }
    }

    /// 窗口重新成为键窗口时更新可见状态 并兑现全局热键带来的搜索框聚焦
    nonisolated func windowDidBecomeKey(_ notification: Notification) {
        Task { @MainActor in
            self.model?.setMainVisible(true)
            self.focusPendingSearch()
        }
    }
}

import AppKit
import ServiceManagement
import SwiftUI

/// 应用共享视图模型
extension AppModel {

    /// 全局唯一实例
    static let shared = AppModel()
}

/// 应用生命周期代理 注册登录项 配置激活策略 跟踪键窗口
final class AppDelegate: NSObject, NSApplicationDelegate {

    /// 启动完成 配置窗口管理器 注册登录项 不打开主窗口
    func applicationDidFinishLaunching(_ notification: Notification) {
        // 显式锚定辅助形态 避免系统的自动提升让程序坞图标在无主窗口时出现
        NSApp.setActivationPolicy(.accessory)
        let model = AppModel.shared
        WindowManager.shared.attach(model: model)
        model.openMainWindow = { key in
            WindowManager.shared.show(selecting: key)
        }
        model.openSettingsWindow = {
            WindowManager.shared.showSettings()
        }
        model.closePanelWindow = {
            WindowManager.shared.closePanels()
        }
        model.applyLaunchAtLogin = { enabled in
            AppDelegate.syncLoginItem(enabled)
        }
        // 启动时按开关状态同步登录项 用户在系统设置里手动改过也能纠正回来
        AppDelegate.syncLoginItem(model.launchAtLogin)
        observeKeyWindow()
        // 小窗口搜索框打开即聚焦 会吞掉方向键 装路由把上下键转为移动选中
        PanelKeyMonitor.install(model: model)
        let hotKeys = GlobalHotKeyController {
            WindowManager.shared.showFromHotKey()
        }
        model.applyHotKey = { combo in
            hotKeys.apply(combo)
        }
        // 启动时按已保存的组合注册全局热键 未设置即停用 被别的应用抢占时把原因留给设置窗口显示
        if let error = model.applyHotKey(model.hotKey) {
            model.hotKeyError = error
        }
        // 延后一拍预创建主窗口 避开启动帧
        DispatchQueue.main.async {
            WindowManager.shared.prepare()
        }
    }

    /// 所有窗口关闭后不退出 应用留在菜单栏
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    /// 点程序坞图标重开主窗口
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            AppModel.shared.openMain(selecting: nil)
        }
        return true
    }

    /// 支持安全可恢复状态
    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }

    /// 应用失活时小窗口随之关闭 同步面板状态
    func applicationDidResignActive(_ notification: Notification) {
        AppModel.shared.setPanelPresented(false)
    }

    /// 按开关状态注册或注销登录项 注册失败时回滚设置开关 只记日志不弹窗
    static func syncLoginItem(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            LogFactory.app.error("sync login item failed \(String(describing: error), privacy: .public)")
            if enabled {
                Task { @MainActor in
                    AppModel.shared.launchAtLoginFailed(enabled)
                }
            }
        }
    }

    /// 监听键窗口变化 主窗口与设置窗口以外的键窗口按小窗口处理
    private func observeKeyWindow() {
        NotificationCenter.default.addObserver(
            forName: NSWindow.didBecomeKeyNotification,
            object: nil,
            queue: .main
        ) { note in
            let key = (note.object as? NSWindow)?.identifier?.rawValue
            Task { @MainActor in
                AppModel.shared.setPanelPresented(key != "PortLensMain" && key != "PortLensSettings")
            }
        }
        NotificationCenter.default.addObserver(
            forName: NSWindow.didResignKeyNotification,
            object: nil,
            queue: .main
        ) { note in
            let key = (note.object as? NSWindow)?.identifier?.rawValue
            if key != "PortLensMain" {
                Task { @MainActor in
                    AppModel.shared.setPanelPresented(false)
                }
            }
        }
    }
}

/// 应用入口 菜单栏图标为唯一常驻场景
@main
struct PortLensApp: App {

    /// 应用生命周期代理
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    /// 共享视图模型
    private var model = AppModel.shared

    /// 场景 菜单栏小窗口 自定义镜头图标 加全局快捷键 设置窗口由窗口管理器手工承载
    var body: some Scene {
        MenuBarExtra {
            MenuBarPanelView()
                .environment(model)
                .frame(width: 400)
        } label: {
            // 资源目录声明模板渲染意图 菜单栏深浅色自动反色
            Image("LensIcon")
                .accessibilityLabel("PortLens")
        }
        .menuBarExtraStyle(.window)
        .commands {
            CommandGroup(replacing: CommandGroupPlacement.newItem) {}
            // 命令菜单不经过窗口环境 显式走语言单例解析 读单例同时建立刷新依赖
            CommandGroup(after: CommandGroupPlacement.appInfo) {
                Button(L10n.shared.tr("打开主窗口")) {
                    model.openMainFromMenu()
                }
                .keyboardShortcut("o", modifiers: .command)
                Divider()
                Button(L10n.shared.tr("刷新端口列表")) {
                    model.refreshNow()
                }
                .keyboardShortcut("r", modifiers: .command)
                Button(L10n.shared.tr("搜索端口、进程名或 PID")) {
                    model.focusSearch()
                }
                .keyboardShortcut("f", modifiers: .command)
                Button(L10n.shared.tr("终止选中进程")) {
                    model.requestKillSelected()
                }
                .keyboardShortcut(.delete, modifiers: .command)
                Divider()
                Button(L10n.shared.tr("设置")) {
                    model.openSettings()
                }
                .keyboardShortcut(",", modifiers: .command)
            }
            CommandGroup(replacing: CommandGroupPlacement.appTermination) {
                Button(L10n.shared.tr("退出 PortLens")) {
                    NSApp.terminate(nil)
                }
                .keyboardShortcut("q", modifiers: .command)
            }
        }
    }
}

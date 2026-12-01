import AppKit
import SwiftUI

/// 小窗口方向键路由 搜索框打开即聚焦 文本输入框会吞掉上下方向键 挂在视图上的移动命令收不到
/// 在应用派发按键事件之前截获 转为移动选中
@MainActor
enum PanelKeyMonitor {

    /// 上方向键的键码
    private static let upKeyCode: UInt16 = 126

    /// 下方向键的键码
    private static let downKeyCode: UInt16 = 125

    /// 安装本地按键监听 应用生命周期内只装一次
    static func install(model: AppModel) {
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            route(event, model: model)
        }
    }

    /// 小窗口里的上下方向键转为移动选中并吞掉事件 其余原样放行
    private static func route(_ event: NSEvent, model: AppModel) -> NSEvent? {
        guard event.keyCode == upKeyCode || event.keyCode == downKeyCode else {
            return event
        }

        // 只在小窗口作为键面时生效 确认弹层打开时方向键不参与
        guard model.keySurface == .panel, model.panelConfirmRow == nil else {
            return event
        }

        // 输入法正在组字时方向键用于选词 不拦截
        if let editor = NSApp.keyWindow?.firstResponder as? NSTextView, editor.hasMarkedText() {
            return event
        }

        model.moveSelection(event.keyCode == upKeyCode ? .up : .down)
        return nil
    }
}

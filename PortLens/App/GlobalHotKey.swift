import AppKit
import Carbon.HIToolbox

/// 全局热键控制器 用 Carbon 注册系统级热键 无需任何权限 回调在主线程
@MainActor
final class GlobalHotKeyController {

    /// 热键按下时调用
    private let fire: () -> Void

    /// Carbon 事件处理句柄
    private var handler: EventHandlerRef?

    /// 当前注册的热键句柄
    private var registered: EventHotKeyRef?

    /// 热键标识 应用内唯一即可
    private let identifier = EventHotKeyID(signature: 0x504C4E53, id: 1)

    /// 初始化时注入按下后的动作 并安装事件处理
    init(fire: @escaping () -> Void) {
        self.fire = fire
        installHandler()
    }

    /// 注册给定组合 传空即停用 返回空表示成功 否则返回失败原因
    func apply(_ combo: HotKeyCombo?) -> String? {
        // 先注销旧热键 再按需注册新的
        if let registered {
            UnregisterEventHotKey(registered)
            self.registered = nil
        }

        guard let combo else {
            return nil
        }

        var reference: EventHotKeyRef?
        let status = RegisterEventHotKey(
            UInt32(combo.keyCode), carbonModifiers(combo.modifiers),
            identifier, GetApplicationEventTarget(), 0, &reference)
        guard status == noErr else {
            return describe(status)
        }

        registered = reference
        return nil
    }

    /// 安装 Carbon 事件处理 把自身指针经上下文交给回调 回调里再取回 应用生命周期内只装一次
    private func installHandler() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let context = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(GetApplicationEventTarget(), { _, _, userData in
            guard let userData else {
                return OSStatus(eventNotHandledErr)
            }

            let target = Unmanaged<GlobalHotKeyController>.fromOpaque(userData).takeUnretainedValue()
            // Carbon 事件在主线程派发 可直接进入主线程隔离域
            MainActor.assumeIsolated {
                target.fire()
            }
            return noErr
        }, 1, &spec, context, &handler)
    }

    /// AppKit 修饰键原始值转 Carbon 修饰键位
    private func carbonModifiers(_ raw: Int) -> UInt32 {
        let flags = NSEvent.ModifierFlags(rawValue: UInt(raw))
        var carbon: UInt32 = 0
        if flags.contains(.command) {
            carbon |= UInt32(cmdKey)
        }

        if flags.contains(.option) {
            carbon |= UInt32(optionKey)
        }

        if flags.contains(.control) {
            carbon |= UInt32(controlKey)
        }

        if flags.contains(.shift) {
            carbon |= UInt32(shiftKey)
        }

        return carbon
    }

    /// 注册失败原因文案
    private func describe(_ status: OSStatus) -> String {
        switch status {
        case OSStatus(eventHotKeyExistsErr):
            return String(localized: "这组按键已被占用 请换一组")
        case OSStatus(eventHotKeyInvalidErr):
            return String(localized: "这组按键无效 请换一组")
        default:
            return String(localized: "注册失败 错误码 \(String(Int(status)))")
        }
    }
}

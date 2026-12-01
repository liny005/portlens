import AppKit
import Carbon.HIToolbox
import SwiftUI

/// 热键文案 把键码与修饰键转成可读组合
@MainActor
enum HotKeyText {

    /// 参与组合的修饰键
    static let modifierMask: NSEvent.ModifierFlags = [.command, .option, .control, .shift]

    /// 有固定名称的键码 Carbon 的键码常量是整数 其余交给系统按当前键盘布局算
    static let namedKeys: [Int: String] = [
        kVK_Space: "Space", kVK_Return: "⏎", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_Escape: "⎋",
        kVK_ForwardDelete: "⌦", kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
        kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
        kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17",
        kVK_F18: "F18", kVK_F19: "F19",
    ]

    /// 组合的可读文案 修饰键顺序固定为 ⌃ ⌥ ⇧ ⌘ 最后是主键
    static func label(_ combo: HotKeyCombo) -> String {
        let flags = NSEvent.ModifierFlags(rawValue: UInt(combo.modifiers))
        var text = ""
        if flags.contains(.control) {
            text += "⌃"
        }

        if flags.contains(.option) {
            text += "⌥"
        }

        if flags.contains(.shift) {
            text += "⇧"
        }

        if flags.contains(.command) {
            text += "⌘"
        }

        return text + keyName(combo.keyCode)
    }

    /// 是否至少含 ⌘ ⌥ ⌃ 之一 只有 ⇧ 的组合会抢普通输入 不允许
    static func hasPrimaryModifier(_ combo: HotKeyCombo) -> Bool {
        let flags = NSEvent.ModifierFlags(rawValue: UInt(combo.modifiers))
        return !flags.intersection([.command, .option, .control]).isEmpty
    }

    /// 键码的显示名
    static func keyName(_ keyCode: UInt16) -> String {
        if let name = namedKeys[Int(keyCode)] {
            return name
        }

        // 造一个空按键事件 让系统按当前键盘布局给出字符
        guard let event = NSEvent.keyEvent(
            with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
            windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "",
            isARepeat: false, keyCode: keyCode),
            let characters = event.characters(byApplyingModifiers: []),
            let first = characters.first else {
            return String(localized: "键 \(String(Int(keyCode)))")
        }

        return String(first).uppercased()
    }
}

/// 热键录制的原生视图 录制时接管键盘焦点 把按下的组合上报
@MainActor
final class HotKeyRecorderView: NSView {

    /// 是否处于录制状态 置真时接管键盘焦点
    var recording = false {
        didSet {
            guard recording != oldValue else {
                return
            }

            // 接管或交还键盘焦点
            if recording {
                window?.makeFirstResponder(self)
            } else if window?.firstResponder === self {
                window?.makeFirstResponder(nil)
            }
        }
    }

    /// 录制结束时调用 传空表示取消
    var onFinish: ((HotKeyCombo?) -> Void)?

    /// 接受键盘焦点
    override var acceptsFirstResponder: Bool {
        true
    }

    /// 焦点被别的控件抢走时结束录制 否则会一直停在请按下新组合
    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if recording, resigned {
            onFinish?(nil)
        }

        return resigned
    }

    /// 按键处理 录制中 Esc 取消 缺少 ⌘ ⌥ ⌃ 的组合忽略 其余上报
    override func keyDown(with event: NSEvent) {
        guard recording else {
            super.keyDown(with: event)
            return
        }

        let modifiers = event.modifierFlags.intersection(HotKeyText.modifierMask)
        // Esc 且不带修饰键 取消录制
        if event.keyCode == UInt16(kVK_Escape), modifiers.isEmpty {
            onFinish?(nil)
            return
        }

        let combo = HotKeyCombo(keyCode: event.keyCode, modifiers: Int(modifiers.rawValue))
        guard HotKeyText.hasPrimaryModifier(combo) else {
            return
        }

        onFinish?(combo)
    }
}

/// 把录制视图接进 SwiftUI 焦点由录制状态驱动 本体不占可见面积
struct HotKeyRecorder: NSViewRepresentable {

    /// 录制状态
    @Binding var recording: Bool

    /// 录制结束的回调 传空表示取消
    let onFinish: (HotKeyCombo?) -> Void

    /// 创建原生视图
    func makeNSView(context: Context) -> HotKeyRecorderView {
        let view = HotKeyRecorderView()
        view.onFinish = onFinish
        return view
    }

    /// 状态变化时同步到原生视图
    func updateNSView(_ nsView: HotKeyRecorderView, context: Context) {
        nsView.onFinish = onFinish
        nsView.recording = recording
    }
}

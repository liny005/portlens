import Foundation
import Observation

/// 界面语言接管单例 持有当前语言的文案包与区域 切换立即生效无需重启
@Observable
final class L10n {

    /// 全局唯一实例
    static let shared = L10n()

    /// 清理旧版写入的 AppleLanguages 覆盖 恢复跟随系统时的真实系统语言 键不存在时为空操作
    private init() {
        UserDefaults.standard.removeObject(forKey: "AppleLanguages")
    }

    /// 界面语言 system 跟随系统 其余为语言标识 持久化
    private(set) var language: String = UserDefaults.standard.string(forKey: "language") ?? "system" {
        didSet {
            UserDefaults.standard.set(language, forKey: "language")
        }
    }

    /// 实际生效语言 跟随系统时解析为包内已有本地化 无匹配回落简体中文
    var effectiveLanguage: String {
        if language != "system" { return language }

        // 包内不含偏好语言时 preferredLocalizations 已自动回落取首个
        return Bundle.main.preferredLocalizations.first ?? "zh-Hans"
    }

    /// 当前语言的文案包 显式语言指向包内 lproj 子包 子包缺失或跟随系统时用主包
    var bundle: Bundle {
        guard let path = Bundle.main.path(forResource: effectiveLanguage, ofType: "lproj"),
              let sub = Bundle(path: path) else { return .main }
        return sub
    }

    /// 当前语言区域 供插值数字与日期按所选语言格式化
    var locale: Locale {
        language == "system" ? .current : Locale(identifier: effectiveLanguage)
    }

    /// 按当前语言解析文案 键与占位符沿用既有 strings 表 查不到时返回键本身
    func tr(_ key: String.LocalizationValue) -> String {
        String(localized: key, bundle: bundle, locale: locale)
    }

    /// 应用新语言 持久化并触发依赖语言单例的全部界面刷新
    func apply(_ raw: String) {
        guard raw != language else { return }
        language = raw
    }
}

import Foundation

/// TEST ONLY —— 中英整句混输验收包用的临时默认值，正式提 PR 前整份删掉，不要带进上游。
///
/// 验收要打开的东西分散在三处：输入页的方案、候选页的「连续多语言输入（实验）」和它的语言列表。
/// 装包后让它们直接可用，省掉逐项去设置里翻：
/// - 选中方案落在小鹤双拼，启用列表保留原有方案再补上双拼，全拼留着好做对照；
/// - 共享文档里的 `multilingual_input` 打开，语言只留中文和英文（这个包没有日文模型）；
/// - 英文混输（`mixed_input.english`）本来就是出厂打开，不需要动。
///
/// 只在这次安装里做一次：App Group 记一个标记，之后用户在设置里的选择不会再被覆盖。
/// App 和键盘扩展都会在建立会话之前调一次，共享文档可写时才会成功；没有完全访问时键盘写不进 App Group，那时保持出厂方案，行为与正式包一致。
enum MixedInputTestDefaults {
  private static let seededKey = "mixedInputTestDefaultsSeeded"

  private static var defaults: UserDefaults {
    UserDefaults(suiteName: InputSchemePreference.appGroupIdentifier) ?? .standard
  }

  /// 建立任何会读共享文档的会话之前调用：先写文档，会话建起来读到的就是验收用的方案与开关。
  static func seedIfNeeded() {
    guard !defaults.bool(forKey: seededKey) else { return }
    var enabled = InputSchemePreference.enabledSchemes
    if !enabled.contains(.shuangpin) { enabled.append(.shuangpin) }
    // 方案写进共享文档，App Group 镜像随之更新；键盘按镜像画键面，设置页按文档显示，两处一致。
    guard InputSchemePreference.save(scheme: .shuangpin, enabled: enabled) else { return }
    // 语言只留中文和英文：日文要单独的模型，这个包没带。
    let written = MetasequoiaInputSessionBridge.updateSharedPreferences { document in
      document["multilingual_input"] = ["enabled": true, "languages": ["chinese", "english"]]
    }
    guard written else { return }
    defaults.set(true, forKey: seededKey)
  }
}

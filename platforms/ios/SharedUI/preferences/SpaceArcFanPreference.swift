import Foundation

/// 空格弧形上滑扇形菜单的本机设置：十格各执行什么动作，以及格子底色的不透明度。
///
/// 存在 App Group，与 `CandidatePanelChipOpacityPreference` 一样只属 iOS 观感：手机键盘自己读，
/// 不写共享文档、不随账号同步。十格都是固定位置，默认值就是第一版的动作表；用户可以在
/// 「键盘设置 → 扇形菜单」里逐格换动作。动作 id 用 `SpaceArcFanActionKind.rawValue`，
/// 这里不 import 键盘扩展的类型，避免 App 与插件的编译依赖倒过来。
enum SpaceArcFanPreference {
  static let actionsKey = "keyboard.spaceArcFan.actions"
  static let backgroundAlphaKey = "keyboard.spaceArcFan.backgroundAlpha"
  static var keys: [String] { [actionsKey, backgroundAlphaKey] }

  /// 默认十格：内圈 候选译文/复制/粘贴/全选/AI 润色，外圈 剪切/常用语/剪贴板/表情/切换语言。
  static let defaultActionIDs = [
    "translation", "copy", "paste", "selectAll", "aiAssist",
    "cut", "phrases", "clipboard", "emoji", "language",
  ]

  /// 格子底色不透明度，按百分比存 0–100；80 是出厂值，比原先的 94 更透一点。
  static let defaultBackgroundPercent = 80
  static let backgroundPercentRange = 30...100
  static let backgroundPercentStep = 5

  /// 设置页里可选的十格动作，顺序与默认十格一致（内圈五格在前）。
  static let actionOptions: [(id: String, title: String)] = [
    ("translation", "候选译文"), ("copy", "复制"), ("paste", "粘贴"), ("selectAll", "全选"),
    ("aiAssist", "AI 润色"),
    ("cut", "剪切"), ("phrases", "常用语"), ("clipboard", "剪贴板"), ("emoji", "表情"),
    ("language", "切换语言"),
  ]

  static var defaults: UserDefaults { InputSchemePreference.appGroupDefaults }

  /// 十格动作 id。存储长度或内容不合法时整份回到出厂值，不做部分接受：半张表会把动作错配到别的格子。
  static var actions: [String] {
    get {
      guard let stored = defaults.string(forKey: actionsKey) else { return defaultActionIDs }
      let ids = stored.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
      guard ids.count == defaultActionIDs.count,
            ids.allSatisfy({ id in actionOptions.contains { $0.id == id } }) else { return defaultActionIDs }
      return ids
    }
    set {
      guard newValue.count == defaultActionIDs.count,
            newValue.allSatisfy({ id in actionOptions.contains { $0.id == id } }) else { return }
      defaults.set(newValue.joined(separator: ","), forKey: actionsKey)
    }
  }

  /// 背景不透明度百分比，范围外的存储值按出厂值读。
  static var backgroundPercent: Int {
    get {
      let raw = defaults.object(forKey: backgroundAlphaKey) as? Int ?? defaultBackgroundPercent
      return backgroundPercentRange.contains(raw) ? raw : defaultBackgroundPercent
    }
    set { defaults.set(backgroundPercentRange.clamped(newValue), forKey: backgroundAlphaKey) }
  }

  /// 供格子绘制用：0–1 的 alpha，默认 0.8。
  static var backgroundAlpha: Double { Double(backgroundPercent) / 100 }

  static func title(for id: String) -> String {
    actionOptions.first { $0.id == id }?.title ?? ""
  }
}

private extension ClosedRange where Bound: Comparable {
  func clamped(_ value: Bound) -> Bound {
    min(max(value, lowerBound), upperBound)
  }
}

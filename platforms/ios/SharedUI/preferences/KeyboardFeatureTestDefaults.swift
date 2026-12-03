import Foundation

/// TEST ONLY —— 编码显示与两个新滑动动作的验收包临时默认值，正式提 PR 前整份删掉，不要带进上游。
///
/// 这一轮新增的东西装包就要能用，省掉逐项去设置里翻：
/// - 工具栏的「嵌 / 栏」按钮：`keyboard.toolbar.preedit` 打开（正式包里缺省关：九键的等宽工具栏放不下，
///   26 键工具栏也已经排得很满，要用时在「键盘工具栏」里自己开）；九键方案下这个按钮不排，编码显示用功能菜单或下滑动作切；
/// - 编码显示先落在编码栏模式（`candidate.preeditDisplay`），内嵌模式用工具栏按钮或字母键下滑当场切回去；
/// - 26 个字母键下滑 = 切换编码显示。字母键下滑原本是「无」，不碰默认落成角标的上滑，符号输入照旧；
/// - 句号键、回车键、中/英键下滑 = 上一个输入方式，并预置 `previousScheme`：正式包里要先手动切过一次方案才有记录，
///   装上这个包第一次滑就能在两个方案之间来回切（`MixedInputTestDefaults` 已把选中方案落在小鹤双拼，预置的是全拼）。
///
/// 只种一次（App Group 记标记）：之后用户在设置里的选择、在按键上改过的绑定都不会再被覆盖。
/// App 与键盘扩展各调一次，没有完全访问时键盘写不进 App Group，App 那次兜住。测试宿主不是这两个 bundle id，
/// 单元测试按正式行为跑，不会被这些默认值污染。
enum KeyboardFeatureTestDefaults {
  private static let seededKey = "keyboardFeatureTestDefaultsSeeded"

  /// 只有真正的 App 与键盘扩展进程才种；测试宿主、各个测试包都不碰。
  private static var applies: Bool {
    guard let identifier = Bundle.main.bundleIdentifier else { return false }
    return ["app.msime.ios", "app.msime.ios.keyboard"].contains(identifier)
  }

  private static var defaults: UserDefaults { InputSchemePreference.appGroupDefaults }

  static func seedIfNeeded() {
    guard applies, !defaults.bool(forKey: seededKey) else { return }
    TouchToolbarLocalPreference.preedit = true
    PreeditDisplayPreference.mode = .bar
    seedSwipeBindings()
    seedPreviousScheme()
    defaults.set(true, forKey: seededKey)
  }

  /// 只补没配过的方向：用户在这一版测试包里改过的绑定，下次启动不会再被盖回去。
  private static func seedSwipeBindings() {
    let encoding = LetterSwipeBinding(action: .preeditDisplay, text: nil)
    let unboundLetters = LetterSwipePreference.letters.filter {
      LetterSwipePreference.stored(letter: $0, direction: .down) == nil
    }
    for letter in unboundLetters {
      LetterSwipePreference.set(encoding, letter: letter, direction: .down)
    }
    let previous = LetterSwipeBinding(action: .previousScheme, text: nil)
    let unboundKeys = [BottomKeySwipeKey.period, .enter, .language].filter {
      BottomKeySwipePreference.stored(key: $0, direction: .down) == nil
    }
    for key in unboundKeys {
      BottomKeySwipePreference.set(previous, key: key, direction: .down)
    }
  }

  /// 预置「上一个输入方式」：取启用列表里第一个不是当前方案的，装上包滑一下就有反应。
  private static func seedPreviousScheme() {
    guard InputSchemePreference.previousScheme == nil else { return }
    let enabled = InputSchemePreference.enabledSchemes
    let current = InputSchemePreference.scheme
    guard let other = enabled.first(where: { $0 != current }) else { return }
    InputSchemePreference.previousScheme = other
  }
}

import Foundation

/// 测试脚手架，只存在于 `ios-gesture-actions-test` 分支，**提 PR 前整文件删除**，调用点一并还原。
///
/// 未签名 IPA 拿不到 App Group（重签后 entitlement 被剥掉），键盘和设置 App 各写各的
/// `UserDefaults.standard`：按键布局、底行滑动、工具栏开关都传不到键盘，常用语文件也落在
/// 各自的 Application Support 里。结果就是这轮新功能在键盘上全停在「没配置过」的默认值，
/// 一个都验不了。这里把这些默认值直接写进键盘进程，让一个未签名包走完所有新功能：
///
/// - 26 键按「长空格」画：符 移到工具栏，「，」上滑出「。」；
/// - 中/英键下滑 = 本地输入，空格下滑 = 撤销（验「恢复最近一次批量删除」）；
/// - 没有共享容器时，给常用语面板放两条带别名的示例（验只显示别名、正文不进截图）。
///
/// 回车键上滑的「换行」本来就是出厂默认（`BottomKeySwipePreference.defaultBinding`），不用在这里补，
/// 微信一类把回车当发送的输入框走 `insertNewline` 的软回车回落。
enum KeyboardTestScaffold {
  /// `MSIMEKeyboardTests` 把键盘源码整份编进来跑单测，测试进程里必须关掉这些默认值，
  /// 否则按键布局、滑动、工具栏的断言会跟着变。真机键盘扩展里这两个标记都不存在。
  private static let runsInTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    || NSClassFromString("XCTestCase") != nil
  static let enabled = !runsInTests

  /// 26 键一律按「长空格」画，nil 表示照设置读。
  static var twentySixKeyStyle: TouchTwentySixKeyStyle? { enabled ? .longSpace : nil }

  /// 工具栏显示方式强制为「隐藏」，用来验「长空格下 符 也跟着消失」。默认 false，工具栏照常可用。
  /// 要验这一支时把 `forceHiddenToolbar` 改成 true 重新出包：隐藏后工具栏只剩品牌和收起，常用语入口也会一起消失。
  private static let forceHiddenToolbar = false
  static var hidesToolbar: Bool { enabled && forceHiddenToolbar }

  /// 没配置过的底行滑动补两个测试动作；用户显式配过的方向一律以配置为准。
  static func bottomSwipe(for key: BottomKeySwipeKey,
                          _ direction: KeyboardLayoutPreference.SwipeDirection) -> LetterSwipeBinding? {
    guard enabled else { return nil }
    switch (key, direction) {
    case (.language, .down): return LetterSwipeBinding(action: .localInput, text: nil)
    case (.space, .down): return LetterSwipeBinding(action: .undo, text: nil)
    default: return nil
    }
  }

  /// 没有 App Group（未签名包）时给常用语面板的两条示例：键盘读不到设置 App 写的常用语，
  /// 面板靠它们才能验「有别名就只显示别名」。只在读出来是空的时候补，读到真数据就不掺。
  static func placeholderPhrases() -> [CommonPhrasesBridge.Phrase]? {
    guard enabled else { return nil }
    guard FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: MSIMEAppEdition.appGroupIdentifier) == nil
    else { return nil }
    return [
      CommonPhrasesBridge.Phrase(id: "test-scaffold-reply", text: "谢谢你，我稍后回复你。", pack: nil, note: "客套回复"),
      CommonPhrasesBridge.Phrase(id: "test-scaffold-meeting", text: "我在开会，晚点联系。", pack: nil, note: "开会中"),
    ]
  }
}

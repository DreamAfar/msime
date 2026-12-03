import Foundation

/// 出测试包时临时补上的输入方式入口。
///
/// 九键双拼还在验证阶段，正式版本里它属于「要用户自己在 App 的输入方式页打开」的方案
/// （`ChineseInputScheme.optInSchemes`），键盘的「输入方式」面板默认看不到它。
/// 测试期间把它直接并进启用列表：面板里能直接切过去，不必先进 App 设置；启用列表也会随
/// 选择写进共享文档，切过去之后重启键盘仍然记得。键位用米旮旯 3，即
/// `NineKeyShuangpinLayout.profile(in:)` 的缺省值，文档里没写过 `nine_key_shuangpin_profile` 时就是它。
///
/// 只在键盘扩展进程里生效（bundle id 是 `app.msime.ios.keyboard`）：App、测试宿主和各测试包按正式行为
/// 读启用列表，单元测试不用跟着改，也不会把临时行为当成正式行为测过去。
///
/// 验证结束后删掉这个文件，并把 `InputSchemePreference.enabledSchemes` 里两处
/// `withTestingSchemes(...)` 还原成原来的 `initial` / `enabled`。
enum NineKeyShuangpinTestDefaults {
  /// 键盘扩展进程里补进启用列表的方案；其他进程为空。
  static var alwaysEnabled: [ChineseInputScheme] {
    Bundle.main.bundleIdentifier == "app.msime.ios.keyboard" ? [.nineKeyShuangpin] : []
  }

  /// 把测试入口并进「输入方式」面板要列的方案。启用列表已经带上它时原样返回；正式版是空的，同样原样返回。
  /// 面板按 `pickerSchemes` 过滤双拼只留一种，九键双拼不是双拼布局（`shuangpinProfile` 为 nil），不会被滤掉。
  static func merging(_ schemes: [ChineseInputScheme]) -> [ChineseInputScheme] {
    let extra = alwaysEnabled
    guard !extra.isEmpty else { return schemes }
    return ChineseInputScheme.allCases.filter { schemes.contains($0) || extra.contains($0) }
  }
}

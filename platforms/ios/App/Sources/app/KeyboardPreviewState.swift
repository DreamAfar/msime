import SwiftUI
import UIKit

/// 键盘页四个分段共用的预览状态。几何、键盘形态、工具栏顶栏和候选栏大小都放在这里，
/// 四页的预览读同一份：在任一分段拖动、点键面类型或改样式，另外三页的预览跟着变。
/// 单列一个文件而不是塞进 DesignKit：它读 `KeyboardLayoutPreference`、`CandidateFontPreference`
/// 和 `KeyboardPreviewToolbarItem`（都在 SharedUI），而 DesignKit 也被只编 `SharedUI/core` 的
/// 服务单测目标带着，放在一起会让那个目标找不到这些类型。
final class KeyboardPreviewState: ObservableObject {
  /// 四个分段和独立打开的页面共用同一份；用户拖过的值切页后仍在，回前台由各页重读偏好校正。
  static let shared: KeyboardPreviewState = {
    let state = KeyboardPreviewState()
    state.reload()
    return state
  }()
  private init() {}

  enum GeometryField { case height, keySpacing, rowSpacing }

  @Published var height: Double = KeyboardLayoutPreference.heightAdjustment
  @Published var keySpacing: Double = KeyboardLayoutPreference.keySpacing
  @Published var rowSpacing: Double = KeyboardLayoutPreference.rowSpacing
  /// 三个分段顶栏画的工具栏按钮，按键盘实际开关算；候选栏分段用自己的候选词行。
  @Published var toolbarItems: [KeyboardPreviewToolbarItem]?
  /// 候选栏分段的候选词行：字号与「候选栏大小」都跟着候选栏页的滑块走。
  @Published var candidateFontSize: Int = CandidateFontPreference.defaultCandidateSize
  @Published var stripScale: CGFloat = 1

  /// 预览画哪一类键面。四个分段共用：在「布局样式」点了 9 键，另外三段也是 9 键，
  /// 切页不会一种键盘两种样子。`nil` 是本版本一类都不提供。
  @Published var kind: TouchKeyLayoutKind?
  /// 14/18 键画哪种字母格；键面类型不是 14/18 键时预览不画字母格。
  @Published var letterGrid: LetterKeyGrid = .fourteenKey
  /// 当前方案决定九键双拼的空格后面有没有 0、要不要画顶部数字行。
  @Published var scheme: ChineseInputScheme = InputSchemePreference.scheme
  /// 底行的中/英键、逗号句号和符隐藏后，预览也不画它们，份额并进空格，与键盘一致。
  @Published var hidesLanguage = KeyboardLayoutPreference.hideLanguageKey
  @Published var hidesPunctuation = KeyboardLayoutPreference.hidePunctuationKey
  @Published var hidesSymbol = KeyboardLayoutPreference.hideSymbolKey
  /// 被单独改过上下滑动作的字母键 → 徽标短名；改完动作后调 `refreshBadges()` 重算。
  @Published var letterBadges: [String: String] = [:]

  /// 一次拖动只记起点，中间帧不发布；松手才保存。
  var dragBase: (height: Double, keySpacing: Double, rowSpacing: Double)?
  enum DragAxis { case vertical, horizontal }
  var dragAxis: DragAxis?
  /// 用户在「布局样式」点过键面类型后，重读文档时不再把类型拨回当前键盘那一类。
  private var kindPicked = false

  // MARK: - 由偏好算出的键盘形态

  var nineKey: Bool { kind == .nineKey }
  /// 只有 14/18 键这一类画字母格。
  var visibleLetterGrid: LetterKeyGrid? { kind == .letterGrid ? letterGrid : nil }
  /// 九键双拼字母层空格后面的 0。
  var nineKeyZero: Bool { scheme == .nineKeyShuangpin }

  /// 四页共用的键盘样式。当前方案不读「按键布局」样式时画标准底行；
  /// 顶部数字行只在键盘真会画时画（九键、笔画、手写、假名、注音都不画）。
  var keyLayout: TouchKeyLayoutStyle {
    let mirrored = TouchKeyLayoutStyle.mirrored
    var style = kind == nil ? TouchKeyLayoutStyle(symbolFirst: mirrored.symbolFirst) : mirrored
    style.numberRow = drawsPhoneNumberRow
    return style
  }

  /// 手机键盘上有没有「按键布局」的顶部数字行：26 键、14 键和 18 键画，九键、笔画、手写、假名和大千不画。
  var drawsPhoneNumberRow: Bool {
    TouchKeyLayoutStyle.mirrored.numberRow && !nineKey && scheme != .japaneseNineKey
      && scheme != .handwriting && !scheme.isStroke && !scheme.isZhuyin
  }

  // MARK: - 读写

  /// 回前台或改完偏好后重读。工具栏项、键面类型和字母键徽标也在这里按文档算，四个分段共用。
  func reload() {
    height = KeyboardLayoutPreference.heightAdjustment
    keySpacing = KeyboardLayoutPreference.keySpacing
    rowSpacing = KeyboardLayoutPreference.rowSpacing
    let document = MetasequoiaInputSessionBridge.loadSharedPreferences()
    scheme = InputSchemePreference.current(in: document).scheme
    let shuangpin = TouchShuangpinLayoutPreference.layout(in: document)
    let wubi = TouchWubiLayoutPreference.layout(in: document)
    if !kindPicked {
      kind = TouchKeyLayoutOffering.edition.initialKind(
        current: TouchKeyLayoutKind.of(scheme, shuangpinLayout: shuangpin, wubiLayout: wubi))
    }
    letterGrid = LetterKeyGrid.of(scheme, shuangpinLayout: shuangpin, wubiLayout: wubi) ?? .fourteenKey
    hidesLanguage = KeyboardLayoutPreference.hideLanguageKey
    hidesPunctuation = KeyboardLayoutPreference.hidePunctuationKey
    hidesSymbol = KeyboardLayoutPreference.hideSymbolKey
    candidateFontSize = CandidateFontPreference.candidateSize(
      in: document, tablet: UIDevice.current.userInterfaceIdiom == .pad)
    stripScale = CandidateFontPreference.barScale(in: document)
    let layout = TouchKeyLayoutStyle.mirrored
    toolbarItems = KeyboardToolbarPreviewRow.items(
      TouchToolbarPreference(in: document),
      phrases: TouchToolbarLocalPreference.phrases,
      scheme: TouchToolbarLocalPreference.scheme,
      hidden: TouchToolbarLocalPreference.hidden,
      keyLayout: layout)
    refreshBadges()
  }

  /// 在「布局样式」点了键面类型：只换预览画哪一类，不写偏好。四个分段一起换。
  func selectKind(_ next: TouchKeyLayoutKind) {
    kind = next
    kindPicked = true
  }

  /// 换了中文键盘：预览回到这个方案对应的那一类，不再停在「布局样式」里点过的那一类。
  func resetKindToCurrent() {
    kindPicked = false
    reload()
  }

  /// 重算字母键徽标：只标单独存过上下滑动作的键，没改过的键不标，预览图保持干净。
  func refreshBadges() {
    var badges: [String: String] = [:]
    for letter in LetterSwipePreference.letters {
      var parts: [String] = []
      for direction in [KeyboardLayoutPreference.SwipeDirection.up, .down] {
        guard let binding = LetterSwipePreference.stored(letter: letter, direction: direction) else { continue }
        // 角标动作直接写符号，其余写动作短名（如「复制」）；自定义文本写文本内容本身。
        if binding.action == .text, !binding.trimmedText.isEmpty {
          parts.append(binding.trimmedText)
        } else {
          parts.append(binding.action.shortTitle(symbol: LetterHintSymbols.hint(for: letter)))
        }
      }
      if !parts.isEmpty { badges[letter] = parts.joined(separator: " ") }
    }
    letterBadges = badges
  }

  /// 只写刚拖动的某一项，避免把后台里键盘改过的其余几何值盖掉。写不进去时调用方重读。
  func save(_ field: GeometryField) -> Bool {
    switch field {
    case .height: KeyboardLayoutPreference.saveGeometry(heightAdjustment: height)
    case .keySpacing: KeyboardLayoutPreference.saveGeometry(keySpacing: keySpacing)
    case .rowSpacing: KeyboardLayoutPreference.saveGeometry(rowSpacing: rowSpacing)
    }
  }
}

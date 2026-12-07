import SwiftUI
import UIKit

/// 键盘页四个分段共用的预览状态。几何、键盘形态、工具栏顶栏、候选栏和字母键提示都放在这里，
/// 四页的预览读同一份：在任一分段拖动、点键面类型、改样式或开关，另外三页的预览跟着变。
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
  /// 候选栏分段的候选词行：候选字号、编码字号和「候选栏大小」都跟着候选栏页的滑块走。
  @Published var candidateFontSize: Int = CandidateFontPreference.defaultCandidateSize
  @Published var preeditFontSize: Int = CandidateFontPreference.defaultPreeditSize
  @Published var stripScale: CGFloat = 1

  /// 预览画哪一类键面。四个分段共用：在「布局样式」点了 9 键，另外三段也是 9 键，
  /// 切页不会一种键盘两种样子。`nil` 是本版本一类都不提供。
  @Published var kind: TouchKeyLayoutKind?
  /// 14/18 键画哪种字母格；键面类型不是 14/18 键时预览不画字母格。
  /// 「布局样式」里 14 键和 18 键是两个胶囊，点的哪个由它记；两类的底行样式共用一套。
  @Published var letterGrid: LetterKeyGrid = .fourteenKey
  /// 当前方案决定九键双拼的空格后面有没有 0、要不要画顶部数字行。
  @Published var scheme: ChineseInputScheme = InputSchemePreference.scheme
  /// 底行的中/英键、逗号句号和符隐藏后，预览也不画它们，份额并进空格，与键盘一致。
  @Published var hidesLanguage = KeyboardLayoutPreference.hideLanguageKey
  @Published var hidesPunctuation = KeyboardLayoutPreference.hidePunctuationKey
  @Published var hidesSymbol = KeyboardLayoutPreference.hideSymbolKey

  /// 字母键右上角的角标、「显示下滑动作提示」和双拼键位提示。三个开关都由四个分段共用：
  /// 在键盘页拨一下，四个分段的预览当场画上或收起，不必回到键盘里试。
  @Published var letterCornerHints = KeyboardLayoutPreference.letterCornerHints
  @Published var letterSwipeHint = KeyboardLayoutPreference.letterSwipeHint
  @Published var swipeSymbols = KeyboardLayoutPreference.swipeSymbols
  @Published var swipeSymbolsDirection = KeyboardLayoutPreference.swipeSymbolsDirection
  @Published var shuangpinHintsEnabled = KeyboardLayoutPreference.shuangpinKeyHints
  /// 当前双拼方案的键位提示表（引擎按方案生成）；全拼、五笔、九键和关掉提示时为空表。
  @Published var shuangpinHints: [String: String] = [:]
  /// 每个字母键底部那一行：双拼键位提示优先，其次下滑动作短名；两个都没有的键不写。
  @Published var letterBottomHints: [String: String] = [:]
  /// 「重置默认」每完成一次加一。四个分段在 `onChange` 里重读自己的偏好：勾选面板是在页面上盖一层弹出的，
  /// 关掉时页面不会 `onAppear`，不重读就还留着重置前的开关、滑块和摘要。
  @Published var resetRevision = 0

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

  /// 回前台或改完偏好后重读。工具栏项、键面类型和字母键提示也在这里按文档算，四个分段共用。
  func reload() {
    height = KeyboardLayoutPreference.heightAdjustment
    keySpacing = KeyboardLayoutPreference.keySpacing
    rowSpacing = KeyboardLayoutPreference.rowSpacing
    let document = MetasequoiaInputSessionBridge.loadSharedPreferences()
    scheme = InputSchemePreference.current(in: document).scheme
    let shuangpin = TouchShuangpinLayoutPreference.layout(in: document)
    let wubi = TouchWubiLayoutPreference.layout(in: document)
    // 用户点过键面类型后（包括 14 键 / 18 键里的哪一个），回前台重读时不再拨回当前键盘那一类。
    if !kindPicked {
      kind = TouchKeyLayoutOffering.edition.initialKind(
        current: TouchKeyLayoutKind.of(scheme, shuangpinLayout: shuangpin, wubiLayout: wubi))
      letterGrid = LetterKeyGrid.of(scheme, shuangpinLayout: shuangpin, wubiLayout: wubi) ?? .fourteenKey
    }
    hidesLanguage = KeyboardLayoutPreference.hideLanguageKey
    hidesPunctuation = KeyboardLayoutPreference.hidePunctuationKey
    hidesSymbol = KeyboardLayoutPreference.hideSymbolKey
    letterCornerHints = KeyboardLayoutPreference.letterCornerHints
    letterSwipeHint = KeyboardLayoutPreference.letterSwipeHint
    swipeSymbols = KeyboardLayoutPreference.swipeSymbols
    swipeSymbolsDirection = KeyboardLayoutPreference.swipeSymbolsDirection
    shuangpinHintsEnabled = KeyboardLayoutPreference.shuangpinKeyHints
    let tablet = UIDevice.current.userInterfaceIdiom == .pad
    candidateFontSize = CandidateFontPreference.candidateSize(in: document, tablet: tablet)
    preeditFontSize = CandidateFontPreference.preeditSize(in: document, tablet: tablet)
    stripScale = CandidateFontPreference.barScale(in: document)
    shuangpinHints = Self.shuangpinHints(for: scheme)
    let layout = TouchKeyLayoutStyle.mirrored
    toolbarItems = KeyboardToolbarPreviewRow.items(
      TouchToolbarPreference(in: document),
      phrases: TouchToolbarLocalPreference.phrases,
      scheme: TouchToolbarLocalPreference.scheme,
      hidden: TouchToolbarLocalPreference.hidden,
      keyLayout: layout)
    refreshBottomHints()
  }

  /// 当前方案的键面提示表：只有双拼方案和粤语双拼有；全拼、五笔、九键等返回空表。
  static func shuangpinHints(for scheme: ChineseInputScheme) -> [String: String] {
    let profile = scheme == .cantoneseShuangpin ? "cantonese" : scheme.shuangpinProfile
    guard let profile else { return [:] }
    return MetasequoiaInputSessionBridge.shuangpinKeyHints(profile: profile)
  }

  /// 在「布局样式」点了键面类型：只换预览画哪一类，不写偏好。四个分段一起换。
  /// 14 键和 18 键是两个胶囊，`grid` 记点的哪一个；两类共用一套底行样式。
  func selectKind(_ next: TouchKeyLayoutKind, grid: LetterKeyGrid? = nil) {
    kind = next
    if next == .letterGrid, let grid { letterGrid = grid }
    kindPicked = true
    refreshBottomHints()
  }

  /// 换了中文键盘：预览回到这个方案对应的那一类，不再停在「布局样式」里点过的那一类。
  func resetKindToCurrent() {
    kindPicked = false
    reload()
  }

  /// 重算字母键底部那一行，规则与键盘一致：双拼键位提示优先，其次下滑动作的短名。
  /// 角标（右上角）已经画了的键不在底部写第二次；下滑总开关关着时只剩双拼提示。
  func refreshBottomHints() {
    let hints = shuangpinHintsEnabled && !nineKey && visibleLetterGrid == nil ? shuangpinHints : [:]
    var bottom: [String: String] = [:]
    for letter in LetterSwipePreference.letters {
      if let hint = hints[letter.uppercased()], !hint.isEmpty {
        bottom[letter] = hint
        continue
      }
      guard letterSwipeHint, swipeSymbols else { continue }
      let stored = LetterSwipePreference.stored(letter: letter, direction: .down)
      let binding = stored ?? (swipeSymbolsDirection.covers(.down) ? .symbol : .none)
      guard binding.isActive, binding.action != .symbol else { continue }
      bottom[letter] = binding.action.shortTitle()
    }
    letterBottomHints = bottom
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

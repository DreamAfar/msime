import SwiftUI

/// 「键盘 › 按键布局」：26 键、14 键与 18 键、9 键三类键面各选一种底行样式，26 键另有「26 键「符」与「123」互换」开关，每一类都有「中/英键放在空格左边」开关（三类是同一个偏好），9 键另有「九键左侧符号」一行，接着是「数字键盘」一组（空格在右列、0 右边或 0 左边，没选过时选中 iOS 原来的「空格在 0 右边」，再加「数字键盘左侧符号」一行），外加顶部数字行开关，对应共享偏好 `touch_twenty_six_key_style`、`touch_fourteen_key_style`、`touch_nine_key_style`、`touch_twenty_six_symbol_first`、`touch_language_key_side`、`touch_nine_key_sidebar_symbols`、`touch_number_pad_space`、`touch_nine_key_digit_sidebar_symbols` 与 `touch_number_row`（`TouchKeyLayoutStyle`）。三端同一套选项和画法，见 .agents/notes/implemented/feature/2026-10-27-touch-key-layout-styles.md、2026-10-29-touch-symbol-first-and-number-pad-space.md、2026-10-29-key-layout-page-redesign.md、2026-10-29-nine-key-sidebar-shared.md 与 2026-10-29-language-key-left-of-space.md。
///
/// 自上而下：键盘页四分段共用的预览头（`KeyboardPreviewPane`，与「标准」不同的键按 `TouchKeyLayoutKind.highlightedSlots` 描强调色）、容器传入的分段控件、样式卡片——卡片里先是键面类型胶囊（`TouchKeyLayoutKind`，只有一类时不画），接着样式胶囊和当前样式的说明（没有副作用的样式不画这一行），之后是开关：26 键先是「符」与「123」互换，每类都有「中/英键放在空格左边」，9 键再接「九键左侧符号」导航行（右侧是当前表的摘要）；样式卡片下面是「数字键盘」一组，选项是同一套等宽胶囊、说明在胶囊下方、再下面是「数字键盘左侧符号」导航行，不画预览，本版本提供任一类键面时都列出；最下面单独一组是顶部数字行开关。两张符号表的编辑页是 `NineKeySidebarEditorView`。键面类型胶囊默认停在用户当前在用的中文键盘那一类；切换只换预览和样式按钮，不写偏好。本版本不提供的键面类型不列进胶囊，既没有中文 26 键也没有 14/18 键时不列顶部数字行开关（`TouchKeyLayoutOffering`）。改动只写刚选的那一项，键盘下次出现或重载文档时当场换上，不打断正在组的字。
struct KeyboardKeyLayoutSettingsView: View {
  /// 嵌在键盘分段容器里时，导航标题和画布底色由容器统一提供。
  var embedded = false
  /// 容器传入的分段控件，画在预览和表单之间。独立打开时为 nil，布局与原样一致。
  var tabBar: AnyView?
  /// 四个分段共用的预览几何。
  @ObservedObject private var previewState = KeyboardPreviewState.shared

  @State private var style = TouchKeyLayoutStyle.mirrored
  @State private var saveFailed = false
  /// 分段控件停在哪一类；本版本一类都不列时为 nil。
  @State private var kind: TouchKeyLayoutKind?
  /// 用户点过分段后，回到前台重读文档时不再把分段拨回当前键盘那一类。
  @State private var kindPicked = false
  /// 14/18 键的预览画哪种字母格：用户当前在用 18 键时画 18 键，否则画 14 键。
  @State private var letterGrid: LetterKeyGrid
  /// 用户隐藏了中/英键时预览也不画它，份额并进空格，与键盘一致。
  @State private var hidesLanguageKey = KeyboardLayoutPreference.hideLanguageKey
  /// 用户隐藏了逗号句号时预览也不画它们，份额并进空格，与键盘一致。
  @State private var hidesPunctuationKey = KeyboardLayoutPreference.hidePunctuationKey
  /// 用户隐藏了符号键盘（底行的 符）时预览也不画它，份额并进空格，与键盘一致。
  @State private var hidesSymbolKey = KeyboardLayoutPreference.hideSymbolKey
  /// 本版本提供哪几类键面，决定分段列哪几类和要不要数字行开关。
  private let offering = TouchKeyLayoutOffering.edition

  init(embedded: Bool = false, tabBar: AnyView? = nil) {
    // 自定义 init 会盖掉成员构造式，分段容器传的两个参数要显式收进来。
    self.embedded = embedded
    self.tabBar = tabBar
    // 先按 App Group 镜像定下分段，页面第一帧就停在对的那一类；出现时再按文档校正（`readPreferences`）。
    let current = Self.currentKeyboard(in: nil)
    _kind = State(initialValue: TouchKeyLayoutOffering.edition.initialKind(current: current.kind))
    _letterGrid = State(initialValue: current.grid)
  }

  var body: some View {
    VStack(spacing: 0) {
      // 预览用四页统一的组件，顶栏画工具栏图标；仍由本页的键面状态驱动，点胶囊时当场更新。
      // 与「标准」不同的键按 `highlightedSlots` 描边，和原来那张整块示意图一样。
      if let kind {
        KeyboardPreviewPane(
          state: previewState, skin: KeyboardTheme.current, nineKey: kind == .nineKey,
          letterGrid: kind == .letterGrid ? letterGrid : nil, keyLayout: style,
          topStrip: previewState.toolbarItems.map { .toolbar($0) } ?? .reserved,
          hidesLanguage: hidesLanguageKey, hidesPunctuation: hidesPunctuationKey,
          hidesSymbol: hidesSymbolKey, highlightedSlots: kind.highlightedSlots(style),
          highlightsSidebar: kind.highlightsSidebar(style),
          identifier: "keyLayoutKeyboardPreview")
      }
      if let tabBar { tabBar }
      ScrollView {
        VStack(spacing: 28) {
          if let kind {
            styleCard(kind)
          }
          if offering.offersAnyGroup { numberPadGroup }
          if offering.numberRow {
            DesignGroup(footer: saveFailed ? SettingsSaveFailure.message : nil) {
              DesignToggleRow(title: "顶部数字行", info: TouchKeyLayoutOffering.numberRowSubtitle,
                              isOn: Binding(get: { style.numberRow }, set: { save(TouchKeyLayoutStyle.save(numberRow: $0)) }))
                .accessibilityIdentifier("keyLayoutNumberRowToggle")
            }
          } else if saveFailed {
            // 没有数字行开关时，保存失败的提示单独放在样式卡片下面。
            Text(SettingsSaveFailure.message).designSubtext()
              .fixedSize(horizontal: false, vertical: true)
              .padding(.horizontal, 20)
              .frame(maxWidth: .infinity, alignment: .leading)
          }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 32)
      }
    }
    .modifier(KeyboardPageChrome(embedded: embedded, title: "按键布局"))
    .reloadOnAppearAndActive(readPreferences)
  }

  /// 样式卡片里的键面类型胶囊：和下面的样式胶囊同一套画法，切换只换预览和本页的样式选项，不写偏好。
  /// 标识符沿用原来的 `keyLayoutKind_*`，UITest 和测试目标里的断言都不用改。
  private func kindPills(_ selected: TouchKeyLayoutKind) -> some View {
    pills(offering.kinds, selected: selected, title: \.title,
          identifier: { $0.identifier }) { next in
      kind = next
      kindPicked = true
    }
  }

  /// 键面类型胶囊、样式胶囊、当前样式的说明和各项开关放在同一张卡片里；预览由统一组件画，由本页状态驱动。
  private func styleCard(_ kind: TouchKeyLayoutKind) -> some View {
    DesignCard {
      VStack(alignment: .leading, spacing: 14) {
        if offering.kinds.count > 1 { kindPills(kind) }
        // 当前样式的说明收进胶囊行末的「?」，没有说明的样式不画。
        HStack(spacing: 0) {
          stylePills(kind)
          if let note = kind.note(style) {
            DesignInfoTip(text: note, subject: "当前样式")
              .padding(.trailing, 12)
              .accessibilityIdentifier("keyLayoutStyleNote")
          }
        }
      }
      .padding(.vertical, 16)
      .frame(maxWidth: .infinity, alignment: .leading)
      if kind == .twentySixKey {
        DesignDivider()
        DesignToggleRow(title: TouchKeyLayoutOffering.symbolFirstTitle, info: TouchKeyLayoutOffering.symbolFirstSubtitle,
                        isOn: Binding(get: { style.symbolFirst }, set: { save(TouchKeyLayoutStyle.save(symbolFirst: $0)) }))
          .accessibilityIdentifier("keyLayoutSymbolFirstToggle")
      }
      DesignDivider()
      DesignToggleRow(title: TouchKeyLayoutOffering.languageLeftTitle, info: TouchKeyLayoutOffering.languageLeftSubtitle,
                      isOn: Binding(get: { style.languageKeySide == .left },
                                    set: { save(TouchKeyLayoutStyle.save(languageKeySide: $0 ? .left : .right)) }))
        .accessibilityIdentifier("keyLayoutLanguageLeftSwitch")
      DesignDivider()
      DesignToggleRow(title: TouchKeyLayoutOffering.hideLanguageTitle, info: TouchKeyLayoutOffering.hideLanguageSubtitle,
                      isOn: Binding(get: { hidesLanguageKey }, set: { enabled in
                        hidesLanguageKey = enabled
                        KeyboardLayoutPreference.hideLanguageKey = enabled
                      }))
        .accessibilityIdentifier("keyLayoutHideLanguageSwitch")
      if kind == .twentySixKey && style.twentySixKey != .commaPeriod {
        DesignDivider()
        DesignToggleRow(title: TouchKeyLayoutOffering.hidePunctuationTitle, info: TouchKeyLayoutOffering.hidePunctuationSubtitle,
                        isOn: Binding(get: { hidesPunctuationKey }, set: { enabled in
                          hidesPunctuationKey = enabled
                          KeyboardLayoutPreference.hidePunctuationKey = enabled
                        }))
          .accessibilityIdentifier("keyLayoutHidePunctuationSwitch")
      }
      if kind == .twentySixKey && style.twentySixKey.drawsSymbols {
        DesignDivider()
        DesignToggleRow(title: TouchKeyLayoutOffering.hideSymbolTitle, info: TouchKeyLayoutOffering.hideSymbolSubtitle,
                        isOn: Binding(get: { hidesSymbolKey }, set: { enabled in
                          hidesSymbolKey = enabled
                          KeyboardLayoutPreference.hideSymbolKey = enabled
                        }))
          .accessibilityIdentifier("keyLayoutHideSymbolSwitch")
      }
      if kind == .letterGrid {
        DesignDivider()
        DesignGroup(title: "字母键宽度", info: TouchFourteenKeyLetterWidths.note) {
          pills(TouchFourteenKeyLetterWidths.allCases, selected: style.letterWidths, title: \.title,
                identifier: { "keyLayoutLetterWidths_\($0.rawValue)" }) {
            save(TouchKeyLayoutStyle.save(letterWidths: $0))
          }
        }
      }
      if kind == .nineKey {
        DesignDivider()
        sidebarLink(.letter)
      }
    }
  }

  /// 打开一张符号栏表的编辑页的导航行：标题取自三端共用的常量，右侧是这张表的摘要，空表时是 iOS 出厂表的摘要（`NineKeySidebar.summary`）。
  private func sidebarLink(_ table: NineKeySidebarTable) -> some View {
    NavigationLink(destination: NineKeySidebarEditorView(table: table)) {
      DesignNavRowLabel(title: table.title, value: NineKeySidebar.summary(style.sidebarSymbols(table)))
    }
    .buttonStyle(PressFillButtonStyle())
    .accessibilityIdentifier("keyLayoutSidebar_\(table.rawValue)")
  }

  /// 「数字键盘」一组：九宫格数字键盘从所有键面都进得去（九键自己的数字层，或其他中文键面、日文、韩文、越南文、藏文、英文和本地模式借来的数字九宫格），所以不跟着分段走。选项用和样式一样的等宽胶囊，说明在胶囊下方，隔一道分隔线是「数字键盘左侧符号」导航行，不画预览。
  private var numberPadGroup: some View {
    DesignGroup(title: TouchKeyLayoutOffering.numberPadTitle, info: TouchKeyLayoutOffering.numberPadFooter) {
      VStack(alignment: .leading, spacing: 14) {
        pills(TouchNumberPadSpace.allCases, selected: style.numberPadSpace, title: \.title,
              identifier: { "keyLayoutNumberPad_\($0.rawValue)" }) { save(TouchKeyLayoutStyle.save(numberPadSpace: $0)) }
      }
      .padding(.vertical, 16)
      .frame(maxWidth: .infinity, alignment: .leading)
      DesignDivider()
      sidebarLink(.digit)
    }
  }

  @ViewBuilder
  private func stylePills(_ kind: TouchKeyLayoutKind) -> some View {
    switch kind {
    case .twentySixKey:
      pills(TouchTwentySixKeyStyle.allCases, selected: style.twentySixKey, title: \.title,
            identifier: { "keyLayout26_\($0.rawValue)" }) { save(TouchKeyLayoutStyle.save(twentySixKey: $0)) }
    case .letterGrid:
      pills(TouchFourteenKeyStyle.allCases, selected: style.fourteenKey, title: \.title,
            identifier: { "keyLayout14_\($0.rawValue)" }) { save(TouchKeyLayoutStyle.save(fourteenKey: $0)) }
    case .nineKey:
      pills(TouchNineKeyStyle.allCases, selected: style.nineKey, title: \.title,
            identifier: { "keyLayout9_\($0.rawValue)" }) { save(TouchKeyLayoutStyle.save(nineKey: $0)) }
    }
  }

  /// 一排等宽的样式胶囊铺满整行，不横向滚动：每类最多四种、名字最长五个字，等分后放得下（数字键盘的三个选项名字长一些，三等分也放得下）；系统字号很大时字跟着缩小。选中的是强调色实底，其余是浅底；点一下立刻写偏好，点已选中的不做事。
  private func pills<Value: Hashable>(
    _ options: [Value], selected: Value, title: @escaping (Value) -> String,
    identifier: @escaping (Value) -> String, onSelect: @escaping (Value) -> Void
  ) -> some View {
    HStack(spacing: 6) {
      ForEach(options, id: \.self) { option in
        let isSelected = option == selected
        Button {
          guard !isSelected else { return }
          onSelect(option)
        } label: {
          Text(title(option))
            .font(.system(size: 14, weight: isSelected ? .semibold : .regular))
            .foregroundStyle(isSelected ? MetasequoiaTheme.onAccent : Color.primary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 36)
            .background(isSelected ? MetasequoiaTheme.accent : MetasequoiaTheme.segBg, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier(option))
        .accessibilityValue(isSelected ? "已选择" : "未选择")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
      }
    }
    .padding(.horizontal, 16)
  }

  /// 写进文档成功时页面换成新值；写不进去时提示并回到文档里存着的值。
  private func save(_ saved: Bool) {
    saveFailed = !saved
    readPreferences()
  }

  private func readPreferences() {
    let document = MetasequoiaInputSessionBridge.loadSharedPreferences()
    // 文档是权威：先抄进 App Group，再从镜像读回页面，两边才是同一个值。
    TouchKeyLayoutStyle.mirror(document)
    style = TouchKeyLayoutStyle.mirrored
    hidesLanguageKey = KeyboardLayoutPreference.hideLanguageKey
    hidesPunctuationKey = KeyboardLayoutPreference.hidePunctuationKey
    hidesSymbolKey = KeyboardLayoutPreference.hideSymbolKey
    let current = Self.currentKeyboard(in: document)
    letterGrid = current.grid
    if !kindPicked { kind = offering.initialKind(current: current.kind) }
  }

  /// 用户当前的中文键盘：属于哪一类、14/18 键画哪种字母格。取文档里的方案和双拼、五笔布局，读不到文档时用 App Group 镜像，与键盘页「中文键盘」一行同一个来源。
  private static func currentKeyboard(in document: [String: Any]?) -> (kind: TouchKeyLayoutKind?, grid: LetterKeyGrid) {
    let scheme = InputSchemePreference.current(in: document).scheme
    let shuangpinLayout = document.map { TouchShuangpinLayoutPreference.layout(in: $0) } ?? TouchShuangpinLayoutPreference.layout
    let wubiLayout = document.map { TouchWubiLayoutPreference.layout(in: $0) } ?? TouchWubiLayoutPreference.layout
    return (TouchKeyLayoutKind.of(scheme, shuangpinLayout: shuangpinLayout, wubiLayout: wubiLayout),
            LetterKeyGrid.of(scheme, shuangpinLayout: shuangpinLayout, wubiLayout: wubiLayout) ?? .fourteenKey)
  }
}

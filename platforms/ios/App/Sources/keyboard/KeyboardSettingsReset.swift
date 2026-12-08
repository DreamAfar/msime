import Foundation
import SwiftUI

/// 「键盘」页右上角「重置默认」里勾的四组，与四个分段一一对应：勾哪组只把那一段的设置恢复成出厂值，
/// 没勾的保持现在的样子。每一组动哪些键写在下面三个键表里（`documentKeys`、`documentPaths`、`localKeys`）。
enum KeyboardSettingsResetScope: String, CaseIterable, Identifiable {
  case keyLayout, layout, candidate, toolbar

  var id: String { rawValue }

  var title: String {
    switch self {
    case .keyLayout: "布局样式"
    case .layout: "键盘设置"
    case .candidate: "候选栏"
    case .toolbar: "工具栏"
    }
  }

  /// 勾选项下面那一行：写清这一组会动到哪些设置，也写清哪几项不动，
  /// 免得把「重置」当成「清空全部」，或者以为中文键盘会被换掉。
  var detail: String {
    switch self {
    case .keyLayout:
      "各类键盘的底行样式、顶部数字行、符号栏和三个隐藏按键开关"
    case .layout:
      "手势、按键反馈、快捷符号、高度与间距、逐键滑动、扇形菜单；不改中文键盘和双拼、五笔键位"
    case .candidate:
      "候选与编码字号、字体、候选栏大小、每页候选数和候选内容；不动云候选服务"
    case .toolbar:
      "显示工具栏按钮开关和工具栏上的按钮"
    }
  }

  /// 共享文档里属于这一组的键：删掉即默认——client-core 保存时本来就不写默认值。
  var documentKeys: [String] {
    switch self {
    case .keyLayout:
      return [TouchKeyLayoutStyle.twentySixKeyDocumentKey, TouchKeyLayoutStyle.fourteenKeyDocumentKey,
              TouchKeyLayoutStyle.nineKeyDocumentKey, TouchKeyLayoutStyle.numberRowDocumentKey,
              TouchKeyLayoutStyle.symbolFirstDocumentKey, TouchKeyLayoutStyle.numberPadSpaceDocumentKey,
              TouchKeyLayoutStyle.nineKeySidebarDocumentKey, TouchKeyLayoutStyle.digitSidebarDocumentKey,
              TouchKeyLayoutStyle.languageKeySideDocumentKey, TouchKeyLayoutStyle.letterWidthsDocumentKey]
    case .layout:
      // 后五项与 `KeyboardLayoutPreference.resetGeometry` 写的是同一批键（间距、行距、高度和两张符号表）。
      return [KeyboardLayoutPreference.shuangpinKeyHintsDocumentKey, KeyboardLayoutPreference.quanpinShiftDocumentKey,
              KeyboardLayoutPreference.nineKeyFlickThresholdDocumentKey, "touch_nine_key_precise",
              TouchOneHandedSidePanel.documentKey,
              "touch_key_spacing_tenths", "touch_row_spacing_tenths", "touch_keyboard_height_adjustment",
              "touch_quick_punctuation_symbols", "touch_return_to_letters_symbols"]
    case .candidate:
      return [CandidateFontPreference.candidateKey, CandidateFontPreference.preeditKey,
              CandidateFontPreference.scaleKey, CandidateFontPreference.familyKey,
              CandidateFontPreference.englishFamilyKey, "shuangpin_preedit_uses_raw", "shuangpin_preedit_separated"]
    case .toolbar:
      return [TouchToolbarPreference.key]
    }
  }

  /// 共享文档里属于这一组的嵌套字段：只删这一项，同层的其他字段原样留着（别的平台还可能在用）。
  var documentPaths: [[String]] {
    switch self {
    case .keyLayout, .toolbar:
      return []
    case .layout:
      // Tab 打开全部候选在 `navigation` 里，只动 `tab`，翻页的其他键保持文档里的样子。
      // 按键音效包在 `plugins.key_sound` 里，只删 `pack`，音量和其他插件配置不动。
      return [["navigation", "tab"], ["plugins", "key_sound", "pack"]]
    case .candidate:
      return [["multilingual_input", "enabled"], ["multilingual_input", "languages"],
              ["mixed_input", "enabled"], ["mixed_input", "english"], ["mixed_input", "minimum_prefix"],
              ["mixed_input", "first_page_count"], ["mixed_input", "symbols"], ["mixed_input", "emoji"],
              ["mixed_input", "kaomoji"], ["word_character", "enabled"]]
    }
  }

  /// 本机 App Group 里属于这一组的键。逐键滑动、长按和底行滑动的表删掉就是出厂状态。
  var localKeys: [String] {
    switch self {
    case .keyLayout:
      return [KeyboardLayoutPreference.hideLanguageKeyKey, KeyboardLayoutPreference.hidePunctuationKeyKey,
              KeyboardLayoutPreference.hideSymbolKeyKey]
    case .layout:
      return [KeyboardLayoutPreference.keySpacingKey, KeyboardLayoutPreference.rowSpacingKey,
              KeyboardLayoutPreference.heightAdjustmentKey, KeyboardLayoutPreference.nineKeyFlickThresholdKey,
              KeyboardLayoutPreference.quickPunctuationSymbolsKey, KeyboardLayoutPreference.returnToLettersSymbolsKey,
              KeyboardLayoutPreference.tabletFullKeysKey, KeyboardLayoutPreference.tabletSplitKey,
              KeyboardLayoutPreference.phoneLandscapeSplitKey, KeyboardLayoutPreference.glideTypingKey,
              KeyboardLayoutPreference.bilingualGlideKey, KeyboardLayoutPreference.cursorSwipeKey,
              KeyboardLayoutPreference.backspaceSwipeSpeedKey, KeyboardLayoutPreference.spaceVoiceKey,
              KeyboardLayoutPreference.swipeSymbolsKey, KeyboardLayoutPreference.swipeSymbolsDirectionKey,
              KeyboardLayoutPreference.letterCornerHintsKey, KeyboardLayoutPreference.letterSwipeHintKey,
              KeyboardLayoutPreference.shuangpinKeyHintsKey, KeyboardLayoutPreference.quanpinShiftKey,
              LetterHoldPreference.enabledKey, LetterSwipePreference.key, LetterHoldPreference.key,
              BottomKeySwipePreference.key,
              KeyboardFeedbackPreference.soundKey, KeyboardFeedbackPreference.hapticsKey,
              KeyboardFeedbackPreference.strengthKey] + SpaceArcFanPreference.keys
    case .candidate:
      return [CloudCandidatePreference.key, CandidatePageSizePreference.key,
              CandidatePanelStylePreference.key, CandidatePanelChipOpacityPreference.key,
              EnglishSuggestionsPreference.enabledKey]
    case .toolbar:
      return TouchToolbarLocalPreference.keys
    }
  }
}

/// 把勾选的分段恢复成出厂值。
///
/// 共享偏好一次写进文档——删掉那几项，缺键就是默认；文档接受了才动本机，免得只改了一半。
/// 本机 App Group 的键直接删，再按文档把镜像和四页预览重新读一遍：键盘下次出现时读到的也是默认值。
enum KeyboardSettingsReset {
  @discardableResult
  static func perform(_ scopes: Set<KeyboardSettingsResetScope>) -> Bool {
    guard !scopes.isEmpty else { return true }
    var documentKeys: [String] = []
    var documentPaths: [[String]] = []
    var localKeys: [String] = []
    for scope in scopes {
      documentKeys += scope.documentKeys
      documentPaths += scope.documentPaths
      localKeys += scope.localKeys
    }
    let written = MetasequoiaInputSessionBridge.updateSharedPreferences { document in
      for key in documentKeys { document.removeValue(forKey: key) }
      for path in documentPaths { remove(path, from: &document) }
    }
    guard written else { return false }
    let defaults = KeyboardLayoutPreference.defaults
    for key in localKeys { defaults.removeObject(forKey: key) }
    // 文档是权威：先抄进 App Group 镜像，再让四页预览按新值重画。
    TouchKeyLayoutStyle.mirror(MetasequoiaInputSessionBridge.loadSharedPreferences())
    let state = KeyboardPreviewState.shared
    // 布局样式重置后预览回到当前键盘那一类，不再停在「布局样式」里点过的那一类。
    if scopes.contains(.keyLayout) { state.resetKindToCurrent() } else { state.reload() }
    state.resetRevision &+= 1
    return true
  }

  /// 删掉文档里的一层嵌套字段；这一层没有这一项时什么都不做，同层的其他字段照旧。
  private static func remove(_ path: [String], from document: inout [String: Any]) {
    guard let head = path.first else { return }
    guard path.count > 1 else {
      document.removeValue(forKey: head)
      return
    }
    guard var child = document[head] as? [String: Any] else { return }
    remove(Array(path.dropFirst()), from: &child)
    document[head] = child
  }
}

/// 「重置默认」的勾选面板：四组分段各一个勾选项，点「重置所选」后再弹一次确认。
/// 二次确认的文案把勾到的分组名字列出来，用户能当场看出会丢哪些设置。
struct KeyboardSettingsResetSheet: View {
  @Environment(\.dismiss) private var dismiss
  /// 默认全勾：多数人点「重置默认」就是想把整套恢复出厂；只想动一段时再取消勾选。
  @State private var scopes = Set(KeyboardSettingsResetScope.allCases)
  @State private var confirming = false
  @State private var saveFailed = false

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(spacing: 20) {
          DesignGroup(footer: "只重置勾选的分段，没勾的保持现在的样子。重置后不能撤销。") {
            ForEach(Array(KeyboardSettingsResetScope.allCases.enumerated()), id: \.element) { pair in
              if pair.offset > 0 { DesignDivider() }
              row(pair.element)
            }
          }
          DesignGroup(footer: saveFailed ? SettingsSaveFailure.message : nil) {
            Button { confirming = true } label: {
              Text("重置所选").font(.system(size: 17))
                .foregroundStyle(scopes.isEmpty ? MetasequoiaTheme.sub : MetasequoiaTheme.danger)
                .padding(.vertical, 8)
                .padding(.horizontal, 20)
                .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressFillButtonStyle())
            .disabled(scopes.isEmpty)
            .accessibilityIdentifier("keyboardResetApply")
          }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
      }
      .designCanvasBackground()
      .navigationTitle("重置默认")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
      .alert("重置这些设置？", isPresented: $confirming) {
        Button("取消", role: .cancel) {}
        Button("重置", role: .destructive) { apply() }
      } message: {
        Text("「\(scopes.map(\.title).sorted().joined(separator: "、"))」会恢复成默认值，改过的设置会丢失，且不能撤销。")
      }
    }
    // 四行加一段说明，半屏就够；系统字号调大时用户可以往上拖。
    .presentationDetents([.medium, .large])
    .presentationDragIndicator(.visible)
  }

  /// 一个勾选项：标题、这一组会重置什么，右侧一枚勾选圈。整行都能点，点一次切换勾选。
  private func row(_ scope: KeyboardSettingsResetScope) -> some View {
    let selected = scopes.contains(scope)
    return Button {
      if selected { scopes.remove(scope) } else { scopes.insert(scope) }
    } label: {
      HStack(spacing: 12) {
        VStack(alignment: .leading, spacing: 2) {
          Text(scope.title).font(.system(size: 17)).foregroundStyle(.primary)
          Text(scope.detail).designSubtext()
            .fixedSize(horizontal: false, vertical: true)
        }
        Spacer(minLength: 8)
        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
          .font(.system(size: 22))
          .foregroundStyle(selected ? MetasequoiaTheme.accent : MetasequoiaTheme.sub)
          .accessibilityHidden(true)
      }
      .padding(.vertical, 10)
      .padding(.horizontal, 20)
      .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
      .contentShape(Rectangle())
    }
    .buttonStyle(PressFillButtonStyle())
    .accessibilityIdentifier("keyboardResetScope_\(scope.rawValue)")
    .accessibilityValue(selected ? "已勾选" : "未勾选")
    .accessibilityAddTraits(selected ? .isSelected : [])
  }

  private func apply() {
    guard KeyboardSettingsReset.perform(scopes) else {
      // 文档没接受这次写入：面板留在原处并提示，别让人以为已经重置了。
      saveFailed = true
      return
    }
    ToastCenter.shared.show("已恢复默认值")
    dismiss()
  }
}

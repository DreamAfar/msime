import SwiftUI

/// 键盘页四个分段共用的预览头：上面是键盘，下面是拖动的提示。键盘的形态、样式、隐藏项和字母键徽标
/// 全从 `KeyboardPreviewState` 读，四个分段因此画出来的键盘逐点相同，只有顶栏不同
/// （三个分段画工具栏图标，候选栏画候选词行）。各页只传自己那份交互：点键进编辑页和「与标准不同」的描边。
struct KeyboardPreviewPane: View {
  @ObservedObject var state: KeyboardPreviewState
  let topStrip: KeyboardPreviewTopStrip
  /// 键盘设置页给被单独改过动作的按键标短名，并可点键进编辑页；其他分段只展示。
  var onLetterTap: ((String) -> Void)? = nil
  /// 点 14/18 键的回调（参数是那一格的字母组）；键盘设置页用它打开逐键设置，其他分段为 nil。
  var onLetterGridTap: ((FourteenKeyLayout.Key) -> Void)? = nil
  /// 正在编辑上下滑动/长按的那个字母键（小写）；键盘设置页在 Sheet 打开时传，预览在它外面描一圈强调色。
  var highlightedLetter: String? = nil
  var onBottomKeyTap: ((BottomKeySwipeKey) -> Void)? = nil
  /// 正在编辑上下滑动/长按的那个底行键；同样在 Sheet 打开时传，预览在那一格外面描一圈强调色。
  var editingBottomKey: BottomKeySwipeKey? = nil
  /// 布局样式分段的反馈：与「标准」不同的底行键在键外侧描强调色；其他分段为空集，不描。
  var highlightedSlots: Set<TouchBottomRowLayout.Slot> = []
  /// 9 键左侧符号栏用了自定义符号表时整栏描强调色；其他分段为 false。
  var highlightsSidebar = false
  var identifier = "keyboardLayoutPreview"

  private static let spacingDragScale: Double = 18
  /// 松手保存写不进去时，提示行改说没保存上。
  @State private var saveFailed = false

  var body: some View {
    VStack(spacing: 6) {
      preview
      Text(dragHint).font(.caption2).foregroundStyle(MetasequoiaTheme.sub)
    }
    .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 8)
  }

  /// 预览图的底行槽位 → 可配的按键；123、地球和 0 没有上下滑设置。
  private func bottomSwipeKey(for slot: TouchBottomRowLayout.Slot) -> BottomKeySwipeKey? {
    switch slot {
    case .space: return .space
    case .language: return .language
    case .symbols: return .symbols
    case .emoji: return .emoji
    case .returnKey: return .enter
    case .comma: return .punctuation
    case .period: return .period
    case .layer, .globe, .zero: return nil
    }
  }

  /// 可配的底行按键 → 预览图的底行槽位，与 `bottomSwipeKey(for:)` 互逆，用来给正在编辑的那一格描边。
  /// 常用标点在预览图里画在逗号那一格（句号另算），所以 `.punctuation` 对 `.comma`。
  private func slot(for key: BottomKeySwipeKey) -> TouchBottomRowLayout.Slot {
    switch key {
    case .space: .space
    case .language: .language
    case .symbols: .symbols
    case .emoji: .emoji
    case .enter: .returnKey
    case .punctuation: .comma
    case .period: .period
    }
  }

  private var preview: some View {
    KeyboardSkinPreview(
      skin: KeyboardTheme.current, nineKey: state.nineKey, letterGrid: state.visibleLetterGrid,
      layout: KeyboardGeometry(keySpacing: state.keySpacing, rowSpacing: state.rowSpacing,
                               showsBottomLanguage: !state.hidesLanguage, hidesPunctuation: state.hidesPunctuation,
                               hidesSymbol: state.hidesSymbol),
      heightAdjustment: state.height, topStrip: topStrip, stripScale: state.stripScale,
      candidateFontSize: state.candidateFontSize, keyLayout: state.keyLayout, nineKeyZero: state.nineKeyZero,
      nineKeyFaces: state.nineKeyFaces,
      highlightedSlots: highlightedSlots, highlightsSidebar: highlightsSidebar,
      letterCornerHints: state.letterCornerHints, bottomHints: state.letterBottomHints,
      preeditFontSize: state.preeditFontSize, preeditText: state.preeditSample,
      candidateExtras: state.candidateExtras, showsSpaceVoice: state.spaceVoice,
      onLetterTap: onLetterTap,
      onLetterGridTap: onLetterGridTap,
      highlightedLetter: highlightedLetter,
      onBottomKeyTap: onBottomKeyTap.map { handler in
        { slot in if let key = bottomSwipeKey(for: slot) { handler(key) } }
      },
      editingSlot: editingBottomKey.map { slot(for: $0) },
      fullDeviceBottom: true)
      .gesture(spacingDrag)
      .accessibilityIdentifier(identifier)
  }

  private var dragHint: String {
    if saveFailed { return SettingsSaveFailure.message }
    switch state.dragAxis {
    case .vertical: return "行间距 \(String(format: "%.1f", state.rowSpacing))"
    case .horizontal: return "按键间距 \(String(format: "%.1f", state.keySpacing))"
    case nil: return "在键盘上左右拖改键距、上下拖改行间距"
    }
  }

  private var spacingDrag: some Gesture {
    DragGesture(minimumDistance: 4)
      .onChanged { value in
        let base = state.dragBase ?? snapshot()
        if state.dragBase == nil { state.dragBase = base }
        let axis = state.dragAxis
          ?? (abs(value.translation.height) >= abs(value.translation.width) ? .vertical : .horizontal)
        state.dragAxis = axis
        switch axis {
        case .vertical:
          state.rowSpacing = KeyboardGeometry.clamped(
            base.rowSpacing + Double(value.translation.height) / Self.spacingDragScale, 4, 10)
        case .horizontal:
          state.keySpacing = KeyboardGeometry.clamped(
            base.keySpacing + Double(value.translation.width) / Self.spacingDragScale, 3, 6)
        }
      }
      .onEnded { _ in
        let axis = state.dragAxis
        state.dragBase = nil
        state.dragAxis = nil
        switch axis {
        case .vertical: save(.rowSpacing)
        case .horizontal: save(.keySpacing)
        case nil: break
        }
      }
  }

  private func snapshot() -> (height: Double, keySpacing: Double, rowSpacing: Double) {
    (state.height, state.keySpacing, state.rowSpacing)
  }

  /// 写不进去时退回文档里的值，并在提示行说明没保存上，与独立打开这一页时的提示一致。
  private func save(_ field: KeyboardPreviewState.GeometryField) {
    saveFailed = !state.save(field)
    if saveFailed { state.reload() }
  }
}

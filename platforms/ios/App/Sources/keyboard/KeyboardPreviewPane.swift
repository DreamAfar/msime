import SwiftUI

/// 键盘页四个分段共用的预览头：把手改高度、键盘上左右拖改键距、上下拖改行间距，下面是键盘本体和提示文字。
/// 几何读写 `KeyboardPreviewState`，所以在任一分段拖动，另外三页的预览跟着变；顶栏按分段传入
/// （布局样式、键盘设置、工具栏画工具栏图标，候选栏画候选词行）。各页仍保留自己的键盘形态参数和点键编辑回调。
struct KeyboardPreviewPane: View {
  @ObservedObject var state: KeyboardPreviewState
  let skin: KeyboardTheme
  let nineKey: Bool
  let letterGrid: LetterKeyGrid?
  let keyLayout: TouchKeyLayoutStyle
  let topStrip: KeyboardPreviewTopStrip
  /// 候选栏分段传当前字号，预览的候选词行跟着字号滑块变；其余分段为 nil，沿用固定样式。
  var candidateFontSize: Int? = nil
  /// 是否隐藏底行的中/英、逗号句号和 符，与键盘设置和按键布局页的开关一致。
  var hidesLanguage = false
  var hidesPunctuation = false
  var hidesSymbol = false
  /// 九键双拼字母层空格后面的 0，键盘设置页按当前方案传。
  var nineKeyZero = false
  /// 布局样式分段的反馈：与「标准」不同的底行键在键外侧描强调色；其他分段为空集，不描。
  var highlightedSlots: Set<TouchBottomRowLayout.Slot> = []
  /// 9 键左侧符号栏用了自定义符号表时整栏描强调色；其他分段为 false。
  var highlightsSidebar = false
  /// 键盘设置页给被单独改过动作的按键标短名，并可点键进编辑页；其他分段只展示。
  var letterBadges: [String: String]? = nil
  var onLetterTap: ((String) -> Void)? = nil
  var onBottomKeyTap: ((BottomKeySwipeKey) -> Void)? = nil
  var identifier = "keyboardLayoutPreview"
  /// 把手读屏时的高度百分比：键盘设置页按自己当前的数字行/iPad 情况算，其他分段用手机 26 键的默认。
  var heightPercentText: ((Double) -> String)? = nil

  @State private var saveFailed = false
  private static let spacingDragScale: Double = 18

  var body: some View {
    VStack(spacing: 6) {
      grip
      preview
      Text(dragHint).font(.caption2).foregroundStyle(MetasequoiaTheme.sub)
    }
    .padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 8)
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

  private var grip: some View {
    Capsule()
      .fill(MetasequoiaTheme.accent.opacity(0.35))
      .frame(width: 44, height: 5)
      .frame(maxWidth: .infinity)
      .frame(height: 26)
      .contentShape(Rectangle())
      .gesture(heightDrag)
      .accessibilityIdentifier("keyboardHeightGrip")
      .accessibilityLabel("键盘高度")
      .accessibilityValue(heightPercent(state.height))
      .accessibilityAdjustableAction { direction in
        state.height = SharedNumber.clamped(
          state.height + (direction == .increment ? 2 : -2), to: KeyboardLayoutPreference.heightAdjustmentRange)
        save(.height)
      }
  }

  private var preview: some View {
    KeyboardSkinPreview(
      skin: skin, nineKey: nineKey, letterGrid: letterGrid,
      layout: KeyboardGeometry(keySpacing: state.keySpacing, rowSpacing: state.rowSpacing,
                               showsBottomLanguage: !hidesLanguage, hidesPunctuation: hidesPunctuation,
                               hidesSymbol: hidesSymbol),
      heightAdjustment: state.height, topStrip: topStrip, stripScale: state.stripScale,
      candidateFontSize: candidateFontSize, keyLayout: keyLayout, nineKeyZero: nineKeyZero,
      highlightedSlots: highlightedSlots, highlightsSidebar: highlightsSidebar,
      letterBadges: letterBadges, onLetterTap: onLetterTap,
      onBottomKeyTap: onBottomKeyTap.map { handler in
        { slot in if let key = bottomSwipeKey(for: slot) { handler(key) } }
      })
      .gesture(spacingDrag)
      .accessibilityIdentifier(identifier)
  }

  private var dragHint: String {
    if saveFailed { return SettingsSaveFailure.message }
    switch state.dragAxis {
    case .vertical: return "行间距 \(String(format: "%.1f", state.rowSpacing))"
    case .horizontal: return "按键间距 \(String(format: "%.1f", state.keySpacing))"
    case nil: return "拖上面的把手改高度，在键盘上左右拖改键距、上下拖改行间距"
    }
  }

  private var heightDrag: some Gesture {
    DragGesture(minimumDistance: 1)
      .onChanged { value in
        let base = state.dragBase ?? snapshot()
        if state.dragBase == nil { state.dragBase = base }
        state.height = SharedNumber.clamped(base.height - Double(value.translation.height),
                                            to: KeyboardLayoutPreference.heightAdjustmentRange)
      }
      .onEnded { _ in
        state.dragBase = nil
        save(.height)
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

  private func heightPercent(_ adjustment: Double) -> String {
    if let heightPercentText { return heightPercentText(adjustment) }
    let keyBlock = KeyboardHeightPercent.portraitKeyBlockHeight(
      tablet: false, numberRow: false, rowSpacing: CGFloat(state.rowSpacing), phoneNumberRow: false)
    return "\(KeyboardHeightPercent.percent(adjustment: CGFloat(adjustment), keyBlock: keyBlock))%"
  }
}

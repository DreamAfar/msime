import SwiftUI
import UIKit

/// 键盘页四个分段共用的预览状态。几何、工具栏顶栏和候选栏大小都放在这里，
/// 四页的预览读同一份：在任一分段拖动把手或按键距，另外三页的预览跟着变。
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

  /// 一次拖动只记起点，中间帧不发布；松手才保存。
  var dragBase: (height: Double, keySpacing: Double, rowSpacing: Double)?
  enum DragAxis { case vertical, horizontal }
  var dragAxis: DragAxis?

  /// 回前台或改完偏好后重读。工具栏项也在这里按文档算，三个分段共用同一行。
  func reload() {
    height = KeyboardLayoutPreference.heightAdjustment
    keySpacing = KeyboardLayoutPreference.keySpacing
    rowSpacing = KeyboardLayoutPreference.rowSpacing
    let document = MetasequoiaInputSessionBridge.loadSharedPreferences()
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

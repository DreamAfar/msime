import UIKit

/// 空格键弧形上滑：按住空格往上弧滑，弹出左右镜像的两层五格扇形菜单，松手落在哪一格就执行哪一格。
/// 手势识别在这一文件，几何、绘制和命中判定在 `SpaceArcFanMenu.swift`，空格原有的横滑移光标、下滑和长按语音不变。
extension KeyboardViewController {
  static let spaceArcFanPanName = "spaceArcFanPan"

  /// 上滑分量够大才接管弧滑；横滑移光标（spaceCursorPan）、下滑和长按语音仍走原路径。
  /// 扇形 pan 与横滑 pan 同时挂在空格上，这里和 `gestureRecognizerShouldBegin` 的 spaceCursorPan 分支用同一个判据。
  func spaceArcFanClaims(_ velocity: CGPoint) -> Bool {
    velocity.x.isFinite && velocity.y.isFinite
      && velocity.y < -120 && abs(velocity.y) > abs(velocity.x) * 0.35
  }

  func installSpaceArcFan(on space: UIButton) {
    let pan = UIPanGestureRecognizer(target: self, action: #selector(handleSpaceArcFanPan(_:)))
    pan.name = Self.spaceArcFanPanName
    pan.maximumNumberOfTouches = 1
    // 接管这次触摸：按钮不会把松手当成点按输入空格，也不会再执行空格的上滑动作。
    pan.cancelsTouchesInView = true
    pan.delegate = self
    space.addGestureRecognizer(pan)
  }

  @objc private func handleSpaceArcFanPan(_ pan: UIPanGestureRecognizer) {
    guard pan.view != nil else { return }
    switch pan.state {
    case .began:
      // 按下空格时按键自己已经按设置振过一次，这里只预热，避免第一次换格时振动慢半拍。
      if hapticsEnabled { keyFeedback.prepare() }
      guard let geometry = spaceArcFanGeometry() else { return }
      spaceArcFan.begin(geometry: geometry, translation: pan.translation(in: view), in: view)
    case .changed:
      spaceArcFan.move(translation: pan.translation(in: view), point: pan.location(in: view))
      arcFanFeedbackIfNeeded(spaceArcFan.cell(at: pan.location(in: view)))
    case .ended:
      let cell = spaceArcFan.cell(at: pan.location(in: view))
      // 松手落在最后高亮的那一格时不再重复振；一次手势都没换过格也要给一次落格反馈。
      arcFanFeedbackIfNeeded(cell)
      spaceArcFan.finish()
      if let cell { performSpaceArcFanAction(cell.action) }
    case .cancelled, .failed:
      spaceArcFan.finish()
    default:
      break
    }
  }

  /// 右盘圆心钉在键盘右下角 (w, h)，左盘镜像在左下角 (0, h)；圆心到键盘顶边的距离就是外半径 h。
  /// 两圈各 60pt：外半径 h、分界 h−60、内半径 h−120。
  /// 底行（约 16% 高）那条水平带裁掉：起点取中弧（分界 h−60）与底行裁剪线的交点方向，
  /// asin(底行高 / 中弧半径) 就是起点偏离水平线的角度；三圈共用这组径向线、五等分扫到顶边。
  /// 这样底边是水平裁剪线而不是径向线，不盖住底排按钮，内圈首格被裁后仍留有可见弧段。
  private func spaceArcFanGeometry() -> SpaceArcFanGeometry? {
    let w = view.bounds.width
    let h = view.bounds.height
    let ringWidth = SpaceArcFanGeometry.ringWidth
    guard w > 0, h > 2 * ringWidth else { return nil }
    let divider = h - ringWidth
    // 中弧与底行上沿交点：从圆心看，水平向左偏下的角度。
    let bottomRow = h * SpaceArcFanGeometry.bottomRowRatio
    let inset = asin(min(1, bottomRow / divider)) * 180 / CGFloat.pi
    let right = CGPoint(x: w, y: h)
    let left = CGPoint(x: 0, y: h)
    return SpaceArcFanGeometry(leftCenter: left, rightCenter: right,
                               innerRadius: h - 2 * ringWidth, outerRadius: h,
                               rightStart: 180 + inset, leftStart: 360 - inset)
  }

  /// 换格才振，沿用键盘设置里的「按键振动」开关与强度，不另造一套触觉。
  private func arcFanFeedbackIfNeeded(_ cell: SpaceArcFanCell?) {
    guard spaceArcFan.feedbackCellChanged(cell), hapticsEnabled else { return }
    hapticStrength.impact(keyFeedback)
    keyFeedback.prepare()
  }
}
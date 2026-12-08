import UIKit

/// 空格键弧形上滑：按住空格往上弧滑，弹出左右镜像的两层四格扇形菜单，松手落在哪一格就执行哪一格。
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
    guard let space = pan.view else { return }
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

  /// 右手以发送键、左手以 123 键为圆心参考，圆心上移到两键的上沿，扇形最底边正好与空格顶部齐平。
  /// 两键只是镜像参考点，这次触摸已被扇形 pan 接管，不会触发它们本来的动作。
  /// 外沿收到键盘顶边留 8pt，内圈与分界半径由布局按外沿比例切。
  private func spaceArcFanGeometry() -> SpaceArcFanGeometry? {
    let anchors = spaceArcFanAnchorKeys()
    guard let enter = anchors.returnKey, let toggle = anchors.toggleKey, !toggle.isHidden else { return nil }
    let right = enter.convert(CGPoint(x: enter.bounds.midX, y: enter.bounds.minY), to: view)
    let left = toggle.convert(CGPoint(x: toggle.bounds.midX, y: toggle.bounds.minY), to: view)
    let bottom = max(right.y, left.y)
    let outer = max(140, bottom - 8)
    return SpaceArcFanGeometry(leftCenter: left, rightCenter: right, outerRadius: outer)
  }

  /// 换格才振，沿用键盘设置里的「按键振动」开关与强度，不另造一套触觉。
  private func arcFanFeedbackIfNeeded(_ cell: SpaceArcFanCell?) {
    guard spaceArcFan.feedbackCellChanged(cell), hapticsEnabled else { return }
    hapticStrength.impact(keyFeedback)
    keyFeedback.prepare()
  }
}

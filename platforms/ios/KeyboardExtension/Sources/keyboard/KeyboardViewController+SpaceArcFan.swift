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

  /// 外弧两端钉在键盘左下角与右上角：两角的弦长就是键盘对角线 D，60° 张角的外半径 R = D。
  /// 圆心取弦中点沿法线往底角外侧移 R·cos30°（√3/2 个对角分量）；左盘按竖轴镜像。
  /// 内圈起点贴键盘底边中点（空格键起手处），两圈在这段半径里等宽。尺寸变化时重算，不依赖按键位置。
  private func spaceArcFanGeometry() -> SpaceArcFanGeometry? {
    let w = view.bounds.width
    let h = view.bounds.height
    guard w > 0, h > 0 else { return nil }
    let diagonal = hypot(w, h)
    let k = (3 as CGFloat).squareRoot() / 2
    let right = CGPoint(x: w / 2 + k * h, y: h / 2 + k * w)
    let left = CGPoint(x: w / 2 - k * h, y: h / 2 + k * w)
    // 内圈起点取右盘圆心到底边中点的距离；两盘镜像，到各自底边中点的距离相同。
    let bottomMid = CGPoint(x: w / 2, y: h)
    let inner = hypot(right.x - bottomMid.x, right.y - bottomMid.y)
    // 起始角都指向靠空格的那一角：右盘指左下角，左盘指右下角；归一化到 0–360。
    let dy = h / 2 - k * w
    let normalize: (CGFloat) -> CGFloat = { $0 < 0 ? $0 + 360 : $0 }
    let rightStart = normalize(atan2(dy, -(w / 2 + k * h)) * 180 / CGFloat.pi)
    let leftStart = normalize(atan2(dy, w / 2 + k * h) * 180 / CGFloat.pi)
    return SpaceArcFanGeometry(leftCenter: left, rightCenter: right, innerRadius: inner,
                               outerRadius: diagonal, rightStart: rightStart, leftStart: leftStart)
  }

  /// 换格才振，沿用键盘设置里的「按键振动」开关与强度，不另造一套触觉。
  private func arcFanFeedbackIfNeeded(_ cell: SpaceArcFanCell?) {
    guard spaceArcFan.feedbackCellChanged(cell), hapticsEnabled else { return }
    hapticStrength.impact(keyFeedback)
    keyFeedback.prepare()
  }
}
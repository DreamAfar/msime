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

  /// 两条定位线（右盘，左盘竖轴镜像）：外圈最外弧与底行的交点落在 123/符 两键之间，
  /// 内圈最内弧与底行的交点落在空格键正中（屏幕水平中心）。两圈共用右上角作外端、
  /// 共用键盘外的同一个圆心，外端顶角与外弧底行交点定 90° 扇形与圆心，内弧底行交点定内半径。
  private func spaceArcFanGeometry() -> SpaceArcFanGeometry? {
    let w = view.bounds.width
    let h = view.bounds.height
    guard w > 0, h > 0 else { return nil }
    // 底行（123/符/空格/中/搜索 一排）约占键盘高度的 16%，两条边的起点都落在这排的上沿。
    let bottomRow = h * 0.16
    let endY = h - bottomRow
    // 123 与符两键之间约在键盘宽度的 18%，外圈最外边从这里起（底行上沿）。
    let outerX = w * 0.18
    // 外端顶角 (w, 0) 与外边起点 (outerX, endY) 定 90° 扇形：弦长固定，外半径 = 弦长/(2·sin半角)，
    // 圆心沿弦法线外移 弦长/(2·tan半角)，两端到圆心距离都等于外半径。
    let chord = hypot(w - outerX, endY)
    let halfAngle = 90 * CGFloat.pi / 360
    let outerRadius = chord / (2 * sin(halfAngle))
    let offset = chord / (2 * tan(halfAngle))
    let nx = endY / chord * offset
    let ny = (w - outerX) / chord * offset
    let right = CGPoint(x: (outerX + w) / 2 + nx, y: endY / 2 + ny)
    let left = CGPoint(x: w - right.x, y: right.y)
    // 内半径取圆心到空格键正中 (w/2, endY) 的距离，内圈最内弧与底行的交点落在屏幕水平中心。
    let inner = hypot(w / 2 - right.x, endY - right.y)
    // 起始角都指向底行那一端：右盘指外边起点，左盘指镜像的外边起点；归一化到 0–360。
    let normalize: (CGFloat) -> CGFloat = { $0 < 0 ? $0 + 360 : $0 }
    let rightStart = normalize(atan2(endY - right.y, outerX - right.x) * 180 / CGFloat.pi)
    let leftStart = normalize(atan2(endY - left.y, w - outerX - left.x) * 180 / CGFloat.pi)
    return SpaceArcFanGeometry(leftCenter: left, rightCenter: right, innerRadius: inner,
                               outerRadius: outerRadius, rightStart: rightStart, leftStart: leftStart)
  }

  /// 换格才振，沿用键盘设置里的「按键振动」开关与强度，不另造一套触觉。
  private func arcFanFeedbackIfNeeded(_ cell: SpaceArcFanCell?) {
    guard spaceArcFan.feedbackCellChanged(cell), hapticsEnabled else { return }
    hapticStrength.impact(keyFeedback)
    keyFeedback.prepare()
  }
}
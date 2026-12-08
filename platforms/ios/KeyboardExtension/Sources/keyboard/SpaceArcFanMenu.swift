import UIKit

/// 空格键弧形上滑的扇形菜单：两层同心环、每层四格，左右手镜像。
/// 圆心（发送键 / 123 键）只作镜像参考点，不触发这两个键本身。
enum SpaceArcFanSide: Equatable {
  case left
  case right
}

/// 八格动作。第一版固定 2×4，动作顺序写在 `SpaceArcFanLayout` 里，尚未做自定义面板。
enum SpaceArcFanActionKind: String, CaseIterable {
  case translation
  case copy
  case paste
  case selectAll
  case cut
  case phrases
  case clipboard
  case emoji
}

/// 一格：ring 0 是内圈（靠空格），ring 1 是外圈；index 从靠近空格的那格起算。
struct SpaceArcFanCell: Equatable {
  let ring: Int
  let index: Int
  let title: String
  let action: SpaceArcFanActionKind
}

/// 扇形几何与固定动作表。命中判定用极坐标：先按半径分圈，再按角度分格。
enum SpaceArcFanLayout {
  /// 内圈从靠空格那格起：空格原来的上滑动作（上屏候选译文）放在第一格。
  static let innerActions: [(String, SpaceArcFanActionKind)] = [
    ("候选译文", .translation), ("复制", .copy), ("粘贴", .paste), ("全选", .selectAll),
  ]
  /// 外圈同向排列。
  static let outerActions: [(String, SpaceArcFanActionKind)] = [
    ("剪切", .cut), ("常用语", .phrases), ("剪贴板", .clipboard), ("表情", .emoji),
  ]

  static let cellsPerRing = 4
  /// 每边扇形扫过 90°，四格各占 22.5°。
  static let sweep: CGFloat = 90
  static let cellSweep: CGFloat = 22.5
  /// 右侧盘以发送键为参考圆心，向左上（180°→270°）铺开；左侧盘镜像向右上（270°→360°）。
  static func startAngle(_ side: SpaceArcFanSide) -> CGFloat {
    side == .right ? 180 : 270
  }

  /// 外沿收到键盘顶边后，内圈与外圈的分界按半径比例切，空格键附近留出内圈的起点。
  static func radii(_ outer: CGFloat) -> (inner: CGFloat, divider: CGFloat, outer: CGFloat) {
    (outer * 0.34, outer * 0.67, outer)
  }

  /// 格子角度区间。右盘从 180° 递增、左盘从 360° 递减，两边的 index 0 都靠空格那格（镜像）。
  static func angleRange(side: SpaceArcFanSide, index: Int) -> (start: CGFloat, end: CGFloat) {
    if side == .right {
      let start = startAngle(side) + CGFloat(index) * cellSweep
      return (start, start + cellSweep)
    }
    let end = 360 - CGFloat(index) * cellSweep
    return (end - cellSweep, end)
  }

  /// 某个角度落在第几格；扇形以外返回 nil。
  static func index(at degrees: CGFloat, side: SpaceArcFanSide) -> Int? {
    let offset: CGFloat
    if side == .right {
      guard degrees >= 180, degrees < 270 else { return nil }
      offset = degrees - 180
    } else {
      // 左盘最后一格贴着 360°（也就是 0°），把 0° 归到 360°。
      let normalized = degrees < 1 ? 360 : degrees
      guard normalized >= 270, normalized <= 360 else { return nil }
      offset = 360 - normalized
    }
    let index = min(Int(offset / cellSweep), cellsPerRing - 1)
    return (0..<cellsPerRing).contains(index) ? index : nil
  }

  static func cell(side: SpaceArcFanSide, ring: Int, index: Int) -> SpaceArcFanCell? {
    guard ring == 0 || ring == 1, (0..<cellsPerRing).contains(index) else { return nil }
    let entry = ring == 0 ? innerActions[index] : outerActions[index]
    return SpaceArcFanCell(ring: ring, index: index, title: entry.0, action: entry.1)
  }

  /// 落点命中哪一格；落在扇形外或半径之外返回 nil（松手不执行动作）。
  static func cell(at point: CGPoint, side: SpaceArcFanSide,
                   center: CGPoint, outerRadius: CGFloat) -> SpaceArcFanCell? {
    let dx = point.x - center.x
    let dy = point.y - center.y
    let distance = hypot(dx, dy)
    let r = radii(outerRadius)
    guard distance >= r.inner, distance <= r.outer else { return nil }
    var degrees = atan2(dy, dx) * 180 / CGFloat.pi
    if degrees < 0 { degrees += 360 }
    guard let index = SpaceArcFanLayout.index(at: degrees, side: side) else { return nil }
    return cell(side: side, ring: distance < r.divider ? 0 : 1, index: index)
  }

  /// 格子的文字位置：半径取圈的中线，角度取格的中线。
  static func centerPoint(of cell: SpaceArcFanCell, side: SpaceArcFanSide,
                          center: CGPoint, outerRadius: CGFloat) -> CGPoint {
    let r = radii(outerRadius)
    let radius = cell.ring == 0 ? (r.inner + r.divider) / 2 : (r.divider + r.outer) / 2
    let range = angleRange(side: side, index: cell.index)
    let angle = (range.start + range.end) / 2 * CGFloat.pi / 180
    return CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
  }
}

/// 只负责画扇形，不接触摸：手势由空格键上的 pan 识别，落格判定在控制器里算。
final class SpaceArcFanMenuView: UIView {
  private var side: SpaceArcFanSide = .right
  private var centerPoint: CGPoint = .zero
  private var outerRadius: CGFloat = 0
  private var highlighted: SpaceArcFanCell?

  func configure(side: SpaceArcFanSide, center: CGPoint, outerRadius: CGFloat) {
    let changed = side != self.side || center != self.centerPoint || outerRadius != self.outerRadius
    self.side = side
    self.centerPoint = center
    self.outerRadius = outerRadius
    if changed { setNeedsDisplay() }
  }

  func highlight(_ cell: SpaceArcFanCell?) {
    guard highlighted != cell else { return }
    highlighted = cell
    setNeedsDisplay()
  }

  override func draw(_ rect: CGRect) {
    guard outerRadius > 0 else { return }
    let r = SpaceArcFanLayout.radii(outerRadius)
    // 与键盘按键、App 里的键盘预览读同一份皮肤 token：自定义皮肤、季节主题和原生系统键盘都跟着变。
    let skin = KeyboardTheme.current
    for ring in 0..<2 {
      let inner = ring == 0 ? r.inner : r.divider
      let outer = ring == 0 ? r.divider : r.outer
      for index in 0..<SpaceArcFanLayout.cellsPerRing {
        guard let cell = SpaceArcFanLayout.cell(side: side, ring: ring, index: index) else { continue }
        let range = SpaceArcFanLayout.angleRange(side: side, index: index)
        let start = range.start * CGFloat.pi / 180
        let end = range.end * CGFloat.pi / 180
        let path = UIBezierPath()
        path.addArc(withCenter: centerPoint, radius: outer, startAngle: start, endAngle: end, clockwise: true)
        path.addArc(withCenter: centerPoint, radius: inner, startAngle: end, endAngle: start, clockwise: false)
        path.close()
        let selected = highlighted == cell
        // 普通格像按键，选中格用回车键那套操作色，文字用设计稿保证可读的那一套。
        let fill = selected ? skin.actionBackground : skin.keyBackground.withAlphaComponent(0.94)
        let foreground = selected ? skin.actionForeground : skin.keyForeground
        fill.setFill()
        path.fill()
        if skin.borderWidth > 0 { skin.borderColor.setStroke() } else { skin.hairline.setStroke() }
        path.lineWidth = max(1, skin.borderWidth)
        path.stroke()
        let center = SpaceArcFanLayout.centerPoint(of: cell, side: side,
                                                   center: centerPoint, outerRadius: outerRadius)
        let attributes: [NSAttributedString.Key: Any] = [
          .font: UIFont.systemFont(ofSize: 13, weight: .medium),
          .foregroundColor: foreground,
        ]
        let title = NSString(string: cell.title)
        let size = title.size(withAttributes: attributes)
        title.draw(at: CGPoint(x: center.x - size.width / 2, y: center.y - size.height / 2),
                   withAttributes: attributes)
      }
    }
  }
}

/// 视图与手势状态。手势解析在 `KeyboardViewController+SpaceArcFan.swift`，这里只保存显示状态和命中结果。
final class SpaceArcFanMenuController {
  private let menuView = SpaceArcFanMenuView()
  private(set) var isActive = false
  private var side: SpaceArcFanSide = .right
  private var center: CGPoint = .zero
  private var outerRadius: CGFloat = 0
  private var attached = false
  /// 起手时的横向位移很小，左右手方向等滑出 40pt 后锁定，避免菜单来回跳。
  private var sideLocked = false
  private var lastFeedbackCell: SpaceArcFanCell?

  /// 高亮格换到另一格才返回 true：键盘按「按键振动」的开关与强度振一次，同一格重复调用不重复振。
  func feedbackCellChanged(_ cell: SpaceArcFanCell?) -> Bool {
    guard let cell, cell != lastFeedbackCell else { return false }
    lastFeedbackCell = cell
    return true
  }

  private func attach(to parent: UIView) {
    guard !attached else { return }
    attached = true
    menuView.isHidden = true
    menuView.isUserInteractionEnabled = false
    menuView.translatesAutoresizingMaskIntoConstraints = false
    parent.addSubview(menuView)
    NSLayoutConstraint.activate([
      menuView.leadingAnchor.constraint(equalTo: parent.leadingAnchor),
      menuView.trailingAnchor.constraint(equalTo: parent.trailingAnchor),
      menuView.topAnchor.constraint(equalTo: parent.topAnchor),
      menuView.bottomAnchor.constraint(equalTo: parent.bottomAnchor),
    ])
  }

  /// 圆心取空格键中心（换算到键盘根视图），外沿收到键盘顶边。
  func begin(center: CGPoint, outerRadius: CGFloat, translation: CGPoint, in parent: UIView) {
    if !isActive { attach(to: parent) }
    isActive = true
    self.center = center
    self.outerRadius = max(140, outerRadius)
    sideLocked = false
    lastFeedbackCell = nil
    side = translation.x >= 0 ? .right : .left
    menuView.configure(side: side, center: self.center, outerRadius: self.outerRadius)
    menuView.highlight(nil)
    menuView.isHidden = false
    parent.bringSubviewToFront(menuView)
  }

  func move(translation: CGPoint, point: CGPoint) {
    guard isActive else { return }
    if !sideLocked, hypot(translation.x, translation.y) > 40 {
      side = translation.x >= 0 ? .right : .left
      sideLocked = true
      menuView.configure(side: side, center: center, outerRadius: outerRadius)
    }
    menuView.highlight(cell(at: point))
  }

  func cell(at point: CGPoint) -> SpaceArcFanCell? {
    guard isActive else { return nil }
    return SpaceArcFanLayout.cell(at: point, side: side, center: center, outerRadius: outerRadius)
  }

  func finish() {
    isActive = false
    lastFeedbackCell = nil
    menuView.isHidden = true
    menuView.highlight(nil)
  }
}

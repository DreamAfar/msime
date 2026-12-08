import UIKit

/// 空格键弧形上滑的扇形菜单：两层同心环、每层五格，左右手镜像。
/// 圆心只是镜像参考点，不触发这两个键本身。
enum SpaceArcFanSide: Equatable {
  case left
  case right
}

/// 十格动作。固定 2×5，动作顺序写在 `SpaceArcFanLayout` 里，尚未做自定义面板。
enum SpaceArcFanActionKind: String, CaseIterable {
  case translation
  case copy
  case paste
  case selectAll
  case aiAssist
  case cut
  case phrases
  case clipboard
  case emoji
  case language
}

/// 一格：ring 0 是内圈（靠圆心），ring 1 是外圈（靠键盘顶边）；index 从靠空格那格起算。
struct SpaceArcFanCell: Equatable {
  let ring: Int
  let index: Int
  let title: String
  let action: SpaceArcFanActionKind
}

/// 扇形几何：圆心钉在键盘底角，外半径到键盘顶边；两圈各 60pt。
/// 底排按钮那一带的扇形被水平裁掉，起始角取中弧（两圈分界）与裁剪线的交点，三圈共用径向线。
struct SpaceArcFanGeometry: Equatable {
  /// 底排按钮占键盘高度的比例，扇形在这一条线以下裁断。
  static let bottomRowRatio: CGFloat = 0.16
  /// 每圈宽度。
  static let ringWidth: CGFloat = 60

  let leftCenter: CGPoint
  let rightCenter: CGPoint
  /// 内圈最内弧半径 = 外半径 − 两圈宽度；外圈最外弧半径 = 键盘高度。
  let innerRadius: CGFloat
  let outerRadius: CGFloat
  /// 右盘 index 0 起始角：中弧与底行裁剪线的交点方向；左盘镜像。
  let rightStart: CGFloat
  let leftStart: CGFloat

  func center(for side: SpaceArcFanSide) -> CGPoint {
    side == .right ? rightCenter : leftCenter
  }

  func startAngle(for side: SpaceArcFanSide) -> CGFloat {
    side == .right ? rightStart : leftStart
  }

  /// 底行上沿：扇形在这条线以下裁掉，不盖住底排按钮。
  var clipY: CGFloat { rightCenter.y * (1 - Self.bottomRowRatio) }

  /// 每盘扫过角度：起始角到顶边（右盘递增到 270°，左盘镜像递减到 270°）。
  var sweep: CGFloat { 270 - rightStart }

  /// 五等分的每格角度。
  var cellSweep: CGFloat { sweep / CGFloat(SpaceArcFanLayout.cellsPerRing) }

  /// 两圈等宽：分界取内圈起点与外沿的中点。
  func radii() -> (inner: CGFloat, divider: CGFloat, outer: CGFloat) {
    SpaceArcFanLayout.radii(inner: innerRadius, outer: outerRadius)
  }
}

/// 扇形几何与固定动作表。命中判定用极坐标：先按半径分圈，再按角度分格。
enum SpaceArcFanLayout {
  /// 内圈/外圈的动作来自本机偏好；读到的 id 都经过白名单校验，转换失败时按第一版顺序回退。
  private static func actions(in ring: Int) -> [(String, SpaceArcFanActionKind)] {
    let ids = SpaceArcFanPreference.actions
    let offset = ring * cellsPerRing
    return (0..<cellsPerRing).compactMap { index in
      let id = ids[offset + index]
      guard let action = SpaceArcFanActionKind(rawValue: id) else { return nil }
      return (SpaceArcFanPreference.title(for: id), action)
    }
  }

  static let cellsPerRing = 5
  /// 分格角度随键盘高度变化：每盘从中弧裁剪角扫到顶边，五等分，见 `SpaceArcFanGeometry.sweep/cellSweep`。

  /// 两圈等宽：分界取内圈起点与外沿的中点。
  static func radii(inner: CGFloat, outer: CGFloat) -> (inner: CGFloat, divider: CGFloat, outer: CGFloat) {
    (inner, (inner + outer) / 2, outer)
  }

  /// 格子角度区间。右盘从起始角递增，左盘从起始角递减，index 0 都靠空格。
  static func angleRange(side: SpaceArcFanSide, index: Int,
                         geometry: SpaceArcFanGeometry) -> (start: CGFloat, end: CGFloat) {
    let base = geometry.startAngle(for: side)
    let step = geometry.cellSweep
    if side == .right {
      let start = base + CGFloat(index) * step
      return (start, start + step)
    }
    let end = base - CGFloat(index) * step
    return (end - step, end)
  }

  /// 某个角度落在第几格；扇形以外返回 nil。
  static func index(at degrees: CGFloat, side: SpaceArcFanSide,
                    geometry: SpaceArcFanGeometry) -> Int? {
    let base = geometry.startAngle(for: side)
    let sweep = geometry.sweep
    let step = geometry.cellSweep
    let offset: CGFloat
    if side == .right {
      let normalized = degrees < base - 180 ? degrees + 360 : degrees
      guard normalized >= base, normalized <= base + sweep else { return nil }
      offset = normalized - base
    } else {
      let normalized = degrees > base + 180 ? degrees - 360 : degrees
      guard normalized >= base - sweep, normalized <= base else { return nil }
      offset = base - normalized
    }
    let index = min(Int(offset / step), cellsPerRing - 1)
    return (0..<cellsPerRing).contains(index) ? index : nil
  }

  static func cell(side: SpaceArcFanSide, ring: Int, index: Int) -> SpaceArcFanCell? {
    guard ring == 0 || ring == 1, (0..<cellsPerRing).contains(index) else { return nil }
    let entry = actions(in: ring)[index]
    return SpaceArcFanCell(ring: ring, index: index, title: entry.0, action: entry.1)
  }

  /// 落点命中哪一格；落在扇形外、半径之外或被底行裁掉的区域返回 nil（松手不执行动作）。
  static func cell(at point: CGPoint, side: SpaceArcFanSide,
                   geometry: SpaceArcFanGeometry) -> SpaceArcFanCell? {
    // 底行按钮那一带被裁掉：内圈首格有一段落在这里，落点不算命中。
    guard point.y <= geometry.clipY else { return nil }
    let center = geometry.center(for: side)
    let dx = point.x - center.x
    let dy = point.y - center.y
    let distance = hypot(dx, dy)
    let r = geometry.radii()
    guard distance >= r.inner, distance <= r.outer else { return nil }
    var degrees = atan2(dy, dx) * 180 / CGFloat.pi
    if degrees < 0 { degrees += 360 }
    guard let index = SpaceArcFanLayout.index(at: degrees, side: side, geometry: geometry) else { return nil }
    return cell(side: side, ring: distance < r.divider ? 0 : 1, index: index)
  }

  /// 格子文字的半径：两圈等宽，都取环中线。
  static func labelRadius(of cell: SpaceArcFanCell,
                          radii r: (inner: CGFloat, divider: CGFloat, outer: CGFloat)) -> CGFloat {
    cell.ring == 0 ? (r.inner + r.divider) / 2 : (r.divider + r.outer) / 2
  }

  /// 格子的文字位置：半径取环中线，角度取格的中线。
  static func centerPoint(of cell: SpaceArcFanCell, side: SpaceArcFanSide,
                          geometry: SpaceArcFanGeometry) -> CGPoint {
    let center = geometry.center(for: side)
    let radius = labelRadius(of: cell, radii: geometry.radii())
    let range = angleRange(side: side, index: cell.index, geometry: geometry)
    let angle = (range.start + range.end) / 2 * CGFloat.pi / 180
    return CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle))
  }
}

/// 只负责画扇形，不接触摸：手势由空格键上的 pan 识别，落格判定在控制器里算。
final class SpaceArcFanMenuView: UIView {
  /// 菜单弹出时压在键盘上的黑色遮罩强度；扇环自己再按偏好画底色。
  static let dimAlpha: CGFloat = 0.15

  /// 遮罩单独一层 view，交给 layer 合成： UIView 默认 isOpaque=true，
  /// 直接在 draw 里铺半透明黑会被当成不透明层画成纯黑，.clear 混合也会失效。
  static func makeDimView() -> UIView {
    let view = UIView()
    view.backgroundColor = UIColor.black.withAlphaComponent(dimAlpha)
    view.isOpaque = false
    view.isUserInteractionEnabled = false
    view.isHidden = true
    return view
  }

  override init(frame: CGRect) {
    super.init(frame: frame)
    isOpaque = false
    backgroundColor = .clear
    isUserInteractionEnabled = false
  }

  required init?(coder: NSCoder) {
    super.init(coder: coder)
    isOpaque = false
    backgroundColor = .clear
    isUserInteractionEnabled = false
  }

  private var side: SpaceArcFanSide = .right
  private var geometry = SpaceArcFanGeometry(leftCenter: .zero, rightCenter: .zero,
                                             innerRadius: 0, outerRadius: 0, rightStart: 0, leftStart: 0)
  private var backgroundAlpha: CGFloat = CGFloat(SpaceArcFanPreference.backgroundAlpha)
  private var highlighted: SpaceArcFanCell?

  func configure(side: SpaceArcFanSide, geometry: SpaceArcFanGeometry) {
    let alpha = CGFloat(SpaceArcFanPreference.backgroundAlpha)
    let changed = side != self.side || geometry != self.geometry || alpha != self.backgroundAlpha
    self.side = side
    self.geometry = geometry
    self.backgroundAlpha = alpha
    if changed { setNeedsDisplay() }
  }

  func highlight(_ cell: SpaceArcFanCell?) {
    guard highlighted != cell else { return }
    highlighted = cell
    setNeedsDisplay()
  }

  override func draw(_ rect: CGRect) {
    // 每次重绘先把旧内容清掉：左右手切换时两个盘会叠在一起、旧高亮也会残留。
    // clear 色配普通填充不会擦掉已有像素，必须用 .clear 混合模式。
    UIRectFillUsingBlendMode(rect, .clear)
    // 15% 遮罩在独立的 dimView 上用 layer 合成，不在这里铺：不透明 layer 上会把半透明黑画成纯黑。
    guard geometry.outerRadius > 0 else { return }
    // 底行按钮那一条水平带裁掉：扇环底边是裁剪线本身，不是径向线。
    // 内圈首格有一段落在这里，裁掉后三圈共用同一组径向线、不盖住底排按钮。
    UIRectClip(CGRect(x: rect.minX, y: rect.minY, width: rect.width,
                      height: max(0, geometry.clipY - rect.minY)))
    let centerPoint = geometry.center(for: side)
    let r = geometry.radii()
    // 与键盘按键、App 里的键盘预览读同一份皮肤 token：自定义皮肤、季节主题和原生系统键盘都跟着变。
    let skin = KeyboardTheme.current
    for ring in 0..<2 {
      let inner = ring == 0 ? r.inner : r.divider
      let outer = ring == 0 ? r.divider : r.outer
      for index in 0..<SpaceArcFanLayout.cellsPerRing {
        guard let cell = SpaceArcFanLayout.cell(side: side, ring: ring, index: index) else { continue }
        let range = SpaceArcFanLayout.angleRange(side: side, index: index, geometry: geometry)
        let start = range.start * CGFloat.pi / 180
        let end = range.end * CGFloat.pi / 180
        let path = UIBezierPath()
        path.addArc(withCenter: centerPoint, radius: outer, startAngle: start, endAngle: end, clockwise: true)
        path.addArc(withCenter: centerPoint, radius: inner, startAngle: end, endAngle: start, clockwise: false)
        path.close()
        let selected = highlighted == cell
        // 普通格像按键，选中格用回车键那套操作色，文字用设计稿保证可读的那一套。
        let fill = selected
          ? skin.actionBackground.withAlphaComponent(backgroundAlpha)
          : skin.keyBackground.withAlphaComponent(backgroundAlpha)
        let foreground = selected ? skin.actionForeground : skin.keyForeground
        fill.setFill()
        path.fill()
        if skin.borderWidth > 0 { skin.borderColor.setStroke() } else { skin.hairline.setStroke() }
        path.lineWidth = max(1, skin.borderWidth)
        path.stroke()
        let center = SpaceArcFanLayout.centerPoint(of: cell, side: side, geometry: geometry)
        // 越靠圆心弧长越短：按这格的弦长收字号，四字标题不会压到格线上。
        let radius = SpaceArcFanLayout.labelRadius(of: cell, radii: r)
        let chord = 2 * radius * sin(geometry.cellSweep / 2 * CGFloat.pi / 180)
        let title = NSString(string: cell.title)
        let font = Self.labelFont(for: title, fitting: chord * 0.86)
        let attributes: [NSAttributedString.Key: Any] = [
          .font: font,
          .foregroundColor: foreground,
        ]
        let size = title.size(withAttributes: attributes)
        title.draw(at: CGPoint(x: center.x - size.width / 2, y: center.y - size.height / 2),
                   withAttributes: attributes)
      }
    }
  }

  /// 标题字号：从 13pt 起按这一格的弦长往下收，最小 10pt。
  private static func labelFont(for title: NSString, fitting width: CGFloat) -> UIFont {
    var size: CGFloat = 13
    while size > 10 {
      let font = UIFont.systemFont(ofSize: size, weight: .medium)
      if title.size(withAttributes: [.font: font]).width <= width { return font }
      size -= 0.5
    }
    return UIFont.systemFont(ofSize: 10, weight: .medium)
  }
}

/// 视图与手势状态。手势解析在 `KeyboardViewController+SpaceArcFan.swift`，这里只保存显示状态和命中结果。
final class SpaceArcFanMenuController {
  private let menuView = SpaceArcFanMenuView()
  /// 与扇形同 frame 的半透明遮罩层，独立 view 由 layer 合成，避免 draw 里半透明黑被画成纯黑。
  private let dimView = SpaceArcFanMenuView.makeDimView()
  private(set) var isActive = false
  private var side: SpaceArcFanSide = .right
  private var geometry = SpaceArcFanGeometry(leftCenter: .zero, rightCenter: .zero,
                                             innerRadius: 0, outerRadius: 0, rightStart: 0, leftStart: 0)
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
    dimView.isHidden = true
    for view in [dimView, menuView] {
      view.translatesAutoresizingMaskIntoConstraints = false
      parent.addSubview(view)
      NSLayoutConstraint.activate([
        view.leadingAnchor.constraint(equalTo: parent.leadingAnchor),
        view.trailingAnchor.constraint(equalTo: parent.trailingAnchor),
        view.topAnchor.constraint(equalTo: parent.topAnchor),
        view.bottomAnchor.constraint(equalTo: parent.bottomAnchor),
      ])
    }
  }

  /// 圆心取键盘底角外侧、外弧两端钉在键盘对角；外沿与两圈半径都由键盘尺寸算。
  func begin(geometry: SpaceArcFanGeometry, translation: CGPoint, in parent: UIView) {
    if !isActive { attach(to: parent) }
    isActive = true
    self.geometry = geometry
    sideLocked = false
    lastFeedbackCell = nil
    side = translation.x >= 0 ? .right : .left
    menuView.configure(side: side, geometry: geometry)
    menuView.highlight(nil)
    dimView.isHidden = false
    menuView.isHidden = false
    parent.bringSubviewToFront(dimView)
    parent.bringSubviewToFront(menuView)
  }

  func move(translation: CGPoint, point: CGPoint) {
    guard isActive else { return }
    if !sideLocked, hypot(translation.x, translation.y) > 40 {
      side = translation.x >= 0 ? .right : .left
      sideLocked = true
      // 换边时重画整个盘；draw 会先清屏，旧盘的格子和旧高亮不会留下来。
      menuView.configure(side: side, geometry: geometry)
    }
    menuView.highlight(cell(at: point))
  }

  func cell(at point: CGPoint) -> SpaceArcFanCell? {
    guard isActive else { return nil }
    return SpaceArcFanLayout.cell(at: point, side: side, geometry: geometry)
  }

  func finish() {
    isActive = false
    lastFeedbackCell = nil
    dimView.isHidden = true
    menuView.isHidden = true
    menuView.highlight(nil)
  }
}
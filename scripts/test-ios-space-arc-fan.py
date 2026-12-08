#!/usr/bin/env python3
"""空格键弧形上滑扇形菜单的本地契约检查。

本机没有 Xcode，无法编译 Swift；这些断言钉住几何/动作表/手势共存的代码约定，
真正的编译和手感仍要靠 iOS CI 与装包验收。
"""

import math
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
KEYBOARD = ROOT / "platforms/ios/KeyboardExtension/Sources/keyboard"
MENU = (KEYBOARD / "SpaceArcFanMenu.swift").read_text(encoding="utf-8")
CONTROLLER = (KEYBOARD / "KeyboardViewController.swift").read_text(encoding="utf-8")
HANDLER = (KEYBOARD / "KeyboardViewController+SpaceArcFan.swift").read_text(encoding="utf-8")
SHARED = ROOT / "platforms/ios/SharedUI"
PREF = (SHARED / "preferences/SpaceArcFanPreference.swift").read_text(encoding="utf-8")
SETTINGS = (ROOT / "platforms/ios/App/Sources/keyboard/SpaceArcFanSettingsView.swift").read_text(encoding="utf-8")


class SpaceArcFanContract(unittest.TestCase):
    def test_two_rings_five_cells_with_fixed_order(self):
        self.assertIn('"translation", "copy", "paste", "selectAll", "aiAssist",', PREF)
        self.assertIn('"cut", "phrases", "clipboard", "emoji", "language",', PREF)
        self.assertIn('("aiAssist", "AI 润色")', PREF)
        self.assertIn('("language", "切换语言")', PREF)
        self.assertIn("static let cellsPerRing = 5", MENU)
        for kind in ("translation", "copy", "paste", "selectAll", "aiAssist",
                     "cut", "phrases", "clipboard", "emoji", "language"):
            self.assertIn("case .{}:".format(kind), CONTROLLER, kind)

    def test_mirrored_side_angles(self):
        self.assertIn("side == .right ? rightStart : leftStart", MENU)
        self.assertIn("static let cellSweep: CGFloat = 18", MENU)
        self.assertIn("static let sweep: CGFloat = 90", MENU)
        # 右盘从起始角递增、左盘递减，index 0 都靠空格，五格各 18°。
        for side, start in (("right", 187.7), ("left", 352.3)):
            for index in range(5):
                angle = start + 18 * (index + 0.5) if side == "right" else start - 18 * (index + 0.5)
                self.assertGreaterEqual(angle, start - 90 if side == "left" else start)
                self.assertLess(angle, start + 90 if side == "right" else start + 1)
        self.assertIn("let offset: CGFloat", MENU)
        self.assertIn("offset = base - normalized", MENU)

    def test_outer_arc_pinned_to_bottom_row_and_top_corner(self):
        # 外圈最外边：底行 123/符 之间 (0.18w, h−底行高) → 顶角 (w, 0)；90° 张角下弦长固定，
        # 外半径 = 弦长/(2·sin半角)，圆心外移 弦长/(2·tan半角)，两端到圆心距离都等于外半径。
        self.assertIn("let bottomRow = h * 0.16", HANDLER)
        self.assertIn("let endY = h - bottomRow", HANDLER)
        self.assertIn("let outerX = w * 0.18", HANDLER)
        self.assertIn("let chord = hypot(w - outerX, endY)", HANDLER)
        self.assertIn("let halfAngle = 90 * CGFloat.pi / 360", HANDLER)
        self.assertIn("let outerRadius = chord / (2 * sin(halfAngle))", HANDLER)
        self.assertIn("let offset = chord / (2 * tan(halfAngle))", HANDLER)
        self.assertIn("let nx = endY / chord * offset", HANDLER)
        self.assertIn("let ny = (w - outerX) / chord * offset", HANDLER)
        self.assertIn("let right = CGPoint(x: (outerX + w) / 2 + nx, y: endY / 2 + ny)", HANDLER)
        self.assertIn("let left = CGPoint(x: w - right.x, y: right.y)", HANDLER)
        self.assertIn("outerRadius: outerRadius", HANDLER)
        # 圆心只从 bounds 算，不再依赖发送键 / 123 键锚点。
        self.assertNotIn("spaceArcFanAnchorKeys()", HANDLER)
        self.assertNotIn("func spaceArcFanAnchorKeys", CONTROLLER)
        # 按典型 iPhone 竖屏尺寸验一遍：外弧两端到圆心距离都等于外半径，张角 90°。
        w, h = 390.0, 290.0
        end_y = h - h * 0.16
        outer_x = w * 0.18
        chord = math.hypot(w - outer_x, end_y)
        half = math.radians(90 / 2)
        radius = chord / (2 * math.sin(half))
        offset = chord / (2 * math.tan(half))
        cx, cy = (outer_x + w) / 2 + end_y / chord * offset, end_y / 2 + (w - outer_x) / chord * offset
        self.assertAlmostEqual(math.hypot(cx - outer_x, cy - end_y), radius, places=6)
        self.assertAlmostEqual(math.hypot(cx - w, cy), radius, places=6)
        a1 = math.degrees(math.atan2(end_y - cy, outer_x - cx))
        a2 = math.degrees(math.atan2(-cy, w - cx))
        self.assertAlmostEqual(abs(a2 - a1), 90.0, places=5)

    def test_inner_ring_reaches_screen_center(self):
        # 内圈最内边：半径取圆心到空格键正中 (w/2, endY)，这条弧与底行的交点落在屏幕水平中心。
        self.assertIn("let inner = hypot(w / 2 - right.x, endY - right.y)", HANDLER)
        w, h = 390.0, 290.0
        end_y = h - h * 0.16
        outer_x = w * 0.18
        chord = math.hypot(w - outer_x, end_y)
        half = math.radians(90 / 2)
        radius = chord / (2 * math.sin(half))
        offset = chord / (2 * math.tan(half))
        cx, cy = (outer_x + w) / 2 + end_y / chord * offset, end_y / 2 + (w - outer_x) / chord * offset
        inner = math.hypot(w / 2 - cx, end_y - cy)
        self.assertLess(inner, radius)
        self.assertGreater(inner, 0)
        start = math.degrees(math.atan2(end_y - cy, outer_x - cx)) % 360
        center_angle = math.degrees(math.atan2(end_y - cy, w / 2 - cx)) % 360
        # 屏幕中心列与底行的交点必须在扇区内，否则内圈弧画不到那里。
        self.assertLessEqual(start, center_angle)
        self.assertLessEqual(center_angle, start + 90)
        # 内圈弧与底行的交点正好是 (w/2, endY)：到圆心距离等于内半径。
        self.assertAlmostEqual(math.hypot(w / 2 - cx, end_y - cy), inner)
        ix = cx + inner * math.cos(math.radians(start))
        iy = cy + inner * math.sin(math.radians(start))
        self.assertTrue(0 <= ix <= w and 0 <= iy <= h)
        # 两圈等宽：分界取内圈与外沿的中点。
        self.assertIn("(inner, (inner + outer) / 2, outer)", MENU)
        self.assertIn("func radii() -> (inner: CGFloat, divider: CGFloat, outer: CGFloat)", MENU)
        self.assertIn("SpaceArcFanLayout.radii(inner: innerRadius, outer: outerRadius)", MENU)

    def test_label_font_follows_cell_chord(self):
        # 越靠圆心弦长越短：字号按格子的弦长往下收，长标题不压格线。
        self.assertIn("let chord = 2 * radius * sin(SpaceArcFanLayout.cellSweep / 2 * CGFloat.pi / 180)", MENU)
        self.assertIn("Self.labelFont(for: title, fitting: chord * 0.86)", MENU)
        self.assertIn("private static func labelFont(for title: NSString, fitting width: CGFloat) -> UIFont", MENU)
        self.assertIn("cell.ring == 0 ? (r.inner + r.divider) / 2 : (r.divider + r.outer) / 2", MENU)

    def test_left_right_anchors_follow_swipe_direction(self):
        # 方向由横向位移决定，起手按当前 side 取对应盘的几何；切换时重画整个盘。
        self.assertIn("side = translation.x >= 0 ? .right : .left", MENU)
        self.assertIn("geometry.center(for: side)", MENU)
        self.assertIn("func center(for side: SpaceArcFanSide) -> CGPoint", MENU)
        self.assertIn("side == .right ? rightCenter : leftCenter", MENU)

    def test_redraw_clears_old_menu_and_overlay(self):
        # clear 色配普通填充不会擦像素，必须走 .clear 混合模式，否则左右两盘和高亮会叠在一起。
        self.assertIn("UIRectFillUsingBlendMode(rect, .clear)", MENU)
        self.assertIn("if changed { setNeedsDisplay() }", MENU)
        self.assertIn("menuView.configure(side: side, geometry: geometry)", MENU)

    def test_dim_overlay_is_separate_opaque_free_view(self):
        # UIView 默认 isOpaque=true，直接在 draw 里铺半透明黑会被当不透明层画成纯黑。
        self.assertIn("static let dimAlpha: CGFloat = 0.15", MENU)
        self.assertIn("static func makeDimView() -> UIView", MENU)
        self.assertIn("view.backgroundColor = UIColor.black.withAlphaComponent(dimAlpha)", MENU)
        self.assertEqual(MENU.count("isOpaque = false"), 3)  # makeDimView + 两个 init
        self.assertEqual(MENU.count("backgroundColor = .clear"), 2)
        self.assertNotIn("UIColor.black.withAlphaComponent(Self.dimAlpha).setFill()", MENU)
        self.assertIn("private let dimView = SpaceArcFanMenuView.makeDimView()", MENU)
        self.assertIn("for view in [dimView, menuView]", MENU)
        self.assertIn("dimView.isHidden = false", MENU)
        self.assertIn("parent.bringSubviewToFront(dimView)", MENU)
        self.assertIn("dimView.isHidden = true", MENU)

    def test_background_alpha_setting_reaches_menu(self):
        self.assertIn('static let backgroundAlphaKey = "keyboard.spaceArcFan.backgroundAlpha"', PREF)
        self.assertIn("static let defaultBackgroundPercent = 80", PREF)
        self.assertIn("static let backgroundPercentRange = 30...100", PREF)
        self.assertIn("static var backgroundAlpha: Double { Double(backgroundPercent) / 100 }", PREF)
        self.assertIn("CGFloat(SpaceArcFanPreference.backgroundAlpha)", MENU)
        self.assertIn("alpha != self.backgroundAlpha", MENU)
        self.assertIn("skin.keyBackground.withAlphaComponent(backgroundAlpha)", MENU)
        self.assertIn("skin.actionBackground.withAlphaComponent(backgroundAlpha)", MENU)

    def test_settings_page_and_preference_are_wired(self):
        self.assertIn('static let actionsKey = "keyboard.spaceArcFan.actions"', PREF)
        self.assertIn("static var keys: [String] { [actionsKey, backgroundAlphaKey] }", PREF)
        self.assertIn("ids.allSatisfy", PREF)
        # SwiftUI View 是 struct：计算属性带 setter 时在里面写回会报 'self' is immutable，
        # 因此 actions 只读，Binding.set 直接写 @AppStorage 的 storedActions。
        self.assertIn("storedActions = next.joined(separator: \",\")", SETTINGS)
        self.assertNotIn("actions = next", SETTINGS)
        self.assertIn("next[index] = value", SETTINGS)
        self.assertIn("backgroundPercent = Int($0.rounded())", SETTINGS)
        # 设置页按五格分组：index < 5 是内圈，取模 5，第 5 格后画分隔线。
        self.assertIn('let ring = index < 5 ? "内圈" : "外圈"', SETTINGS)
        self.assertIn("let slot = index % 5 + 1", SETTINGS)
        self.assertIn("if index == 4 { DesignDivider() }", SETTINGS)
        layout = (ROOT / "platforms/ios/App/Sources/keyboard/KeyboardLayoutSettingsView.swift").read_text(encoding="utf-8")
        self.assertIn("SpaceArcFanSettingsView()", layout)
        # 扇形菜单不在四段里，嵌入分段容器时也要能看到入口；候选栏/工具栏才受 embedded 限制。
        fan_link = layout.index("NavigationLink(destination: SpaceArcFanSettingsView())")
        embedded_if = layout.index("if !embedded {")
        self.assertLess(fan_link, embedded_if)
        self.assertIn("SpaceArcFanPreference.keys", (ROOT / "platforms/ios/App/Sources/keyboard/KeyboardSettingsReset.swift").read_text(encoding="utf-8"))

    def test_hit_test_uses_polar_ring_and_angle(self):
        self.assertIn("let distance = hypot(dx, dy)", MENU)
        self.assertIn("guard distance >= r.inner, distance <= r.outer else { return nil }", MENU)
        self.assertIn("var degrees = atan2(dy, dx) * 180 / CGFloat.pi", MENU)
        self.assertIn("guard let index = SpaceArcFanLayout.index(at: degrees, side: side, geometry: geometry) else { return nil }", MENU)
        self.assertIn("ring: distance < r.divider ? 0 : 1", MENU)

        # 同一套公式的边界：index 0 都靠空格，360° 落在左盘第一格而不是最后一格。
        # 以典型尺寸算出的起始角为准：右盘指底行外边起点，左盘指镜像的外边起点。
        w, h = 390.0, 290.0
        end_y = h - h * 0.16
        outer_x = w * 0.18
        d = math.hypot(w - outer_x, end_y)
        half = math.radians(90 / 2)
        radius = d / (2 * math.sin(half))
        offset = d / (2 * math.tan(half))
        cx, cy = (outer_x + w) / 2 + end_y / d * offset, end_y / 2 + (w - outer_x) / d * offset
        right_start = math.degrees(math.atan2(end_y - cy, outer_x - cx)) % 360
        left_start = math.degrees(math.atan2(end_y - cy, w - outer_x - cx)) % 360

        r_inner = math.hypot(w / 2 - cx, end_y - cy)
        r_divider = (r_inner + d) / 2

        def cell(point, radius, side):
            distance = math.hypot(point[0], point[1])
            if not r_inner <= distance <= d:
                return None
            degrees = math.degrees(math.atan2(point[1], point[0])) % 360
            base = right_start if side == "right" else left_start
            if side == "right":
                normalized = degrees + 360 if degrees < base - 180 else degrees
                if not base <= normalized <= base + 90:
                    return None
                offset = normalized - base
            else:
                normalized = degrees - 360 if degrees > base + 180 else degrees
                if not base - 90 <= normalized <= base:
                    return None
                offset = base - normalized
            index = min(int(offset / 18), 4)
            return (0 if distance < r_divider else 1, index)

        # 右盘：内圈取靠中的半径，index 0 朝左下角、index 4 朝右上角。
        r_in = r_inner + (r_divider - r_inner) / 2
        right_first = (r_in * math.cos(math.radians(right_start + 9)),
                       r_in * math.sin(math.radians(right_start + 9)))
        right_last = (r_in * math.cos(math.radians(right_start + 81)),
                      r_in * math.sin(math.radians(right_start + 81)))
        self.assertEqual(cell(right_first, r_in, "right"), (0, 0))
        self.assertEqual(cell(right_last, r_in, "right"), (0, 4))
        # 左盘：index 0 靠右下角，index 4 靠左上角。
        left_first = (r_in * math.cos(math.radians(left_start - 9)),
                      r_in * math.sin(math.radians(left_start - 9)))
        left_last = (r_in * math.cos(math.radians(left_start - 81)),
                     r_in * math.sin(math.radians(left_start - 81)))
        self.assertEqual(cell(left_first, r_in, "left"), (0, 0))
        self.assertEqual(cell(left_last, r_in, "left"), (0, 4))
        # 外圈：同一角度换成外圈半径，ring 应为 1。
        r_out = (r_divider + d) / 2
        outer_cell = (r_out * math.cos(math.radians(right_start + 9)),
                      r_out * math.sin(math.radians(right_start + 9)))
        self.assertEqual(cell(outer_cell, r_out, "right"), (1, 0))
        # 半径之外不命中。
        self.assertIsNone(cell((d * 2, -d * 2), d, "right"))

    def test_arc_gesture_takes_over_only_upward_swipe(self):
        self.assertIn('pan.name = Self.spaceArcFanPanName', HANDLER)
        self.assertIn('static let spaceArcFanPanName = "spaceArcFanPan"', HANDLER)
        self.assertIn("pan.cancelsTouchesInView = true", HANDLER)
        self.assertIn("pan.delegate = self", HANDLER)
        self.assertIn("velocity.y < -120 && abs(velocity.y) > abs(velocity.x) * 0.35", HANDLER)
        # delegate 里上滑判据与横滑移光标共用，弧滑时横滑让位，纯横滑不受影响。
        self.assertIn('if gestureRecognizer.name == Self.spaceArcFanPanName', CONTROLLER)
        self.assertIn("abs(velocity.x) > abs(velocity.y) && !spaceArcFanClaims(velocity)", CONTROLLER)

    def test_space_key_swipe_up_disabled_down_kept(self):
        self.assertIn("installSpaceArcFan(on: space)", CONTROLLER)
        self.assertIn("if key == .space {", CONTROLLER)
        self.assertIn("guard direction == .down else { return nil }", CONTROLLER)
        self.assertIn("原来上滑的候选译文挪进菜单第一格", CONTROLLER)

    def test_ten_actions_reuse_existing_entries(self):
        for call in (
            "commitHighlightedCandidateTranslation()",
            "copySelectedText(cutting: false)",
            "pasteClipboardText()",
            "selectAllDocumentText()",
            "showKeyboardAI()",
            "copySelectedText(cutting: true)",
            "showPhrasesPanel()",
            "showClipboardHistory()",
            "showEmojiPicker()",
            "toggleInputMode()",
        ):
            self.assertIn(call, CONTROLLER, call)

    def test_menu_is_overlay_without_blocking_keys(self):
        self.assertEqual(MENU.count("isUserInteractionEnabled = false"), 3)  # dimView + 两个 init
        self.assertIn("parent.addSubview(view)", MENU)
        self.assertIn("parent.bringSubviewToFront(menuView)", MENU)
        self.assertIn("let menuView = SpaceArcFanMenuView()", MENU)
        self.assertIn("let spaceArcFan = SpaceArcFanMenuController()", CONTROLLER)

    def test_appearance_follows_keyboard_skin(self):
        # 与键盘按键、App 里的键盘预览读同一份主题；原生皮肤下落到系统键盘 token。
        self.assertIn("let skin = KeyboardTheme.current", MENU)
        for token in ("skin.keyBackground", "skin.keyForeground", "skin.actionBackground",
                      "skin.actionForeground", "skin.hairline", "skin.borderWidth", "skin.borderColor"):
            self.assertIn(token, MENU, token)
        for wrong in ("UIColor.label", "UIColor.systemBlue", "UIColor.secondarySystemBackground", "UIColor.separator"):
            self.assertNotIn(wrong, MENU, wrong)

    def test_haptics_reuse_keyboard_setting(self):
        self.assertIn("if hapticsEnabled { keyFeedback.prepare() }", HANDLER)
        self.assertIn("spaceArcFan.feedbackCellChanged(cell)", HANDLER)
        self.assertIn("hapticStrength.impact(keyFeedback)", HANDLER)
        self.assertIn("func feedbackCellChanged(_ cell: SpaceArcFanCell?) -> Bool", MENU)
        self.assertEqual(MENU.count("lastFeedbackCell = nil"), 2)
        # 振动相关项只在支持的设备上出现：这里没有绕过 KeyboardFeedbackPreference 直接建 generator。
        self.assertNotIn("UIImpactFeedbackGenerator(", HANDLER)

    def test_release_commits_highlighted_cell_only(self):
        self.assertIn("let cell = spaceArcFan.cell(at: pan.location(in: view))", HANDLER)
        self.assertIn("if let cell { performSpaceArcFanAction(cell.action) }", HANDLER)
        self.assertIn("case .cancelled, .failed:", HANDLER)
        self.assertIn("menuView.highlight(nil)", MENU)
        # 圆心只是镜像参考点：不发送回车、不切数字页。
        self.assertNotIn("handleReturn()", HANDLER)
        self.assertNotIn("showKeyboardLayer", HANDLER)


if __name__ == "__main__":
    unittest.main(verbosity=2)
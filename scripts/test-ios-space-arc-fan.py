#!/usr/bin/env python3
"""空格键弧形上滑扇形菜单的本地契约检查。

本机没有 Xcode，无法编译 Swift；这些断言钉住几何/动作表/手势共存的代码约定，
真正的编译和手感仍要靠 iOS CI 与装包验收。
"""

import math
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
KEYBOARD = ROOT / "platforms/ios/KeyboardExtension/Sources/keyboard"
MENU = (KEYBOARD / "SpaceArcFanMenu.swift").read_text(encoding="utf-8")
CONTROLLER = (KEYBOARD / "KeyboardViewController.swift").read_text(encoding="utf-8")
HANDLER = (KEYBOARD / "KeyboardViewController+SpaceArcFan.swift").read_text(encoding="utf-8")


class SpaceArcFanContract(unittest.TestCase):
    def test_two_rings_four_cells_with_fixed_order(self):
        self.assertIn('("候选译文", .translation), ("复制", .copy), ("粘贴", .paste), ("全选", .selectAll)', MENU)
        self.assertIn('("剪切", .cut), ("常用语", .phrases), ("剪贴板", .clipboard), ("表情", .emoji)', MENU)
        self.assertIn("static let cellsPerRing = 4", MENU)
        for kind in ("translation", "copy", "paste", "selectAll", "cut", "phrases", "clipboard", "emoji"):
            self.assertIn("case .{}:".format(kind), CONTROLLER, kind)

    def test_mirrored_side_angles(self):
        self.assertIn("side == .right ? 180 : 270", MENU)
        self.assertIn("static let cellSweep: CGFloat = 22.5", MENU)
        self.assertIn("static let sweep: CGFloat = 90", MENU)
        # 右侧盘向左上（180→270），左侧盘向右上（270→360），动作顺序都从靠空格那格起。
        for side, start in (("right", 180), ("left", 270)):
            titles = ("候选译文", "复制", "粘贴", "全选") if side == "right" else ("剪切", "常用语", "剪贴板", "表情")
            for index, title in enumerate(titles):
                angle = start + 22.5 * (index + 0.5) if side == "right" else 360 - 22.5 * (index + 0.5)
                self.assertGreaterEqual(angle, start)
                self.assertLess(angle, start + 90)
        self.assertIn("let offset: CGFloat", MENU)
        self.assertIn("offset = 360 - normalized", MENU)

    def test_radius_reaches_Keyboard_top_edge(self):
        self.assertIn("(outer * 0.34, outer * 0.67, outer)", MENU)
        self.assertIn("outerRadius: max(0, center.y - 8)", HANDLER)
        self.assertIn("space.convert(CGPoint(x: space.bounds.midX, y: space.bounds.midY), to: view)", HANDLER)

    def test_hit_test_uses_polar_ring_and_angle(self):
        self.assertIn("let distance = hypot(dx, dy)", MENU)
        self.assertIn("guard distance >= r.inner, distance <= r.outer else { return nil }", MENU)
        self.assertIn("var degrees = atan2(dy, dx) * 180 / CGFloat.pi", MENU)
        self.assertIn("guard let index = SpaceArcFanLayout.index(at: degrees, side: side) else { return nil }", MENU)
        self.assertIn("ring: distance < r.divider ? 0 : 1", MENU)
        self.assertIn("let end = 360 - CGFloat(index) * cellSweep", MENU)

        # 同一套公式的边界：index 0 都靠空格，360° 落在左盘第一格而不是最后一格。
        def cell(dx, dy, side):
            distance = math.hypot(dx, dy)
            if not 100 <= distance <= 300:
                return None
            degrees = math.degrees(math.atan2(dy, dx)) % 360
            if side == "right":
                if not 180 <= degrees < 270:
                    return None
                offset = degrees - 180
            else:
                normalized = 360 if degrees < 1 else degrees
                if not 270 <= normalized <= 360:
                    return None
                offset = 360 - normalized
            index = min(int(offset / 22.5), 3)
            return (0 if distance < 200 else 1, index)

        self.assertEqual(cell(-150, -10, "right"), (0, 0))
        self.assertEqual(cell(-10, -150, "right"), (0, 3))
        self.assertEqual(cell(0, -150, "right"), None)
        self.assertEqual(cell(150, -10, "left"), (0, 0))
        self.assertEqual(cell(10, -150, "left"), (0, 3))
        self.assertEqual(cell(-150, -10, "left"), None)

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

    def test_eight_actions_reuse_existing_entries(self):
        for call in (
            "commitHighlightedCandidateTranslation()",
            "copySelectedText(cutting: false)",
            "pasteClipboardText()",
            "selectAllDocumentText()",
            "copySelectedText(cutting: true)",
            "showPhrasesPanel()",
            "showClipboardHistory()",
            "showEmojiPicker()",
        ):
            self.assertIn(call, CONTROLLER, call)

    def test_menu_is_overlay_without_blocking_keys(self):
        self.assertIn("menuView.isUserInteractionEnabled = false", MENU)
        self.assertIn("parent.addSubview(menuView)", MENU)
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

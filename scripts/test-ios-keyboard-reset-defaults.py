#!/usr/bin/env python3
"""iOS 键盘页右上角「重置默认」：四段共用一张勾选面板，勾哪段只重置哪段，二次确认后才写偏好。

键盘页是四个分段共用的容器，恢复默认放在它的导航栏右上角，而不是某一页里——四段各有一份设置，
用户想重置时不必先切到对应的分段。面板列出布局样式、键盘设置、候选栏、工具栏四项，默认全勾，
点「重置所选」后再弹一次确认；确认后共享文档里的那几项一次删掉（缺键即默认），文档接受了才动本机
App Group 的键，最后按文档重算镜像和四页预览。勾选面板盖在页面上弹出，关掉时页面不会重新出现，
所以四个分段都按 `KeyboardPreviewState.resetRevision` 重读自己的偏好，页面上的开关和滑块当场换成新值。
本脚本钉住这些接线和每一组负责的键，免得以后有人往「布局样式」里塞一个候选栏的键。
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
KEYBOARD = ROOT / "platforms/ios/App/Sources/keyboard"
TABS = KEYBOARD / "KeyboardSettingsTabsView.swift"
RESET = KEYBOARD / "KeyboardSettingsReset.swift"
LAYOUT_PAGE = KEYBOARD / "KeyboardLayoutSettingsView.swift"
STATE = ROOT / "platforms/ios/App/Sources/app/KeyboardPreviewState.swift"
# 四个分段：重置面板上的四项与它们一一对应，每一项都要在重置后重读自己的偏好。
PAGES = [
    KEYBOARD / "KeyboardKeyLayoutSettingsView.swift",
    LAYOUT_PAGE,
    ROOT / "platforms/ios/App/Sources/settings/CandidateOptionsSettingsView.swift",
    KEYBOARD / "KeyboardToolbarSettingsView.swift",
]


def member(source: str, signature: str) -> str:
    """从 `signature` 起到同一类型里下一个成员（两格缩进的声明或文档注释）为止的源码。"""
    start = source.index(signature)
    following = re.search(r"\n  (?:private |fileprivate |@ViewBuilder|///|var |func |init)", source[start + len(signature):])
    return source[start:start + len(signature) + following.start()] if following else source[start:]


def case_block(block: str, *names: str) -> str:
    """`block` 里 `case .name` 那一段；几个名字写在同一个 case 里时（`.keyLayout, .toolbar:`）一起返回。"""
    starts = [block.index(f"    case .{name}") for name in names if f"    case .{name}" in block]
    if not starts:
        raise AssertionError(f"none of {names} in block")
    start = min(starts)
    rest = block[start + 1:]
    # 到下一个 case 或这个计算属性结尾为止，别把后面的类型和函数一起算进来。
    following = re.search(r"\n    case \.|\n  \}", rest)
    return block[start:start + 1 + (following.start() if following else len(rest))]


class KeyboardResetDefaultsContract(unittest.TestCase):
    def setUp(self):
        self.tabs = TABS.read_text()
        self.reset = RESET.read_text()

    def test_button_sits_in_the_shared_keyboard_pages_navigation_bar(self):
        # 按钮在容器上，四个分段都有；不是某一页的按钮，所以切页不会有时有、有时没有。
        self.assertIn("ToolbarItem(placement: .topBarTrailing) {", self.tabs)
        self.assertIn('Button("重置默认") { showsReset = true }', self.tabs)
        self.assertIn('.accessibilityIdentifier("keyboardResetDefaults")', self.tabs)
        self.assertIn(".sheet(isPresented: $showsReset) { KeyboardSettingsResetSheet() }", self.tabs)
        self.assertIn("@State private var showsReset = false", self.tabs)
        # 旧的页内「恢复默认」被这套四段共用的重置取代：同一页两个重置入口会让人不知道该点哪个。
        self.assertNotIn("appResetKeyboardSettings", LAYOUT_PAGE.read_text())
        self.assertNotIn("resetGroup", LAYOUT_PAGE.read_text())

    def test_sheet_lists_the_four_sections_in_page_order(self):
        self.assertIn("case keyLayout, layout, candidate, toolbar", self.reset)
        for title in ("布局样式", "键盘设置", "候选栏", "工具栏"):
            self.assertIn(f'"{title}"', self.reset)
        # 顺序与页面上的四个分段一致，勾选项默认全选。
        self.assertIn("ForEach(Array(KeyboardSettingsResetScope.allCases.enumerated()), id: \\.element)", self.reset)
        self.assertIn("@State private var scopes = Set(KeyboardSettingsResetScope.allCases)", self.reset)
        self.assertIn('.accessibilityIdentifier("keyboardResetScope_\\(scope.rawValue)")', self.reset)
        self.assertIn("Text(scope.detail)", self.reset)

    def test_reset_asks_once_more_before_it_writes(self):
        # 勾选面板上的按钮只负责弹出确认；真正写偏好的只有确认框里的「重置」。
        self.assertIn("Button { confirming = true } label: {", self.reset)
        self.assertIn('Text("重置所选")', self.reset)
        self.assertIn('.accessibilityIdentifier("keyboardResetApply")', self.reset)
        self.assertIn('.alert("重置这些设置？", isPresented: $confirming)', self.reset)
        self.assertIn('Button("重置", role: .destructive) { apply() }', self.reset)
        # 确认文案把勾到的分组名字列出来，用户能当场看出会丢哪些设置。
        self.assertIn("scopes.map(\\.title).sorted().joined", self.reset)
        self.assertLess(self.reset.index("Button { confirming = true }"), self.reset.index("Button(\"重置\", role: .destructive) { apply() }"))

    def test_document_is_written_before_the_local_keys_are_cleared(self):
        write = self.reset.index("let written = MetasequoiaInputSessionBridge.updateSharedPreferences")
        guard = self.reset.index("guard written else { return false }")
        clear = self.reset.index("for key in localKeys { defaults.removeObject(forKey: key) }")
        self.assertLess(write, guard)
        self.assertLess(guard, clear)
        # 一次写完文档里的所有勾选项，不逐项保存：中途失败会留下半套新半套旧的值。
        self.assertIn("for key in documentKeys { document.removeValue(forKey: key) }", self.reset)
        self.assertIn("for path in documentPaths { remove(path, from: &document) }", self.reset)
        # 写完之后按文档重算镜像和四页预览；布局样式重置后预览回到当前键盘那一类。
        self.assertIn("TouchKeyLayoutStyle.mirror(MetasequoiaInputSessionBridge.loadSharedPreferences())", self.reset)
        self.assertIn("if scopes.contains(.keyLayout) { state.resetKindToCurrent() } else { state.reload() }", self.reset)
        self.assertIn("state.resetRevision &+= 1", self.reset)
        self.assertIn("ToastCenter.shared.show(\"已恢复默认值\")", self.reset)

    def test_each_section_only_touches_its_own_keys(self):
        document_keys = member(self.reset, "  var documentKeys: [String] {")
        document_paths = member(self.reset, "  var documentPaths: [[String]] {")
        local_keys = member(self.reset, "  var localKeys: [String] {")

        style_doc = case_block(document_keys, "keyLayout")
        for key in ("TouchKeyLayoutStyle.twentySixKeyDocumentKey", "TouchKeyLayoutStyle.fourteenKeyDocumentKey",
                    "TouchKeyLayoutStyle.nineKeyDocumentKey", "TouchKeyLayoutStyle.numberRowDocumentKey",
                    "TouchKeyLayoutStyle.symbolFirstDocumentKey", "TouchKeyLayoutStyle.numberPadSpaceDocumentKey",
                    "TouchKeyLayoutStyle.nineKeySidebarDocumentKey", "TouchKeyLayoutStyle.digitSidebarDocumentKey",
                    "TouchKeyLayoutStyle.languageKeySideDocumentKey", "TouchKeyLayoutStyle.letterWidthsDocumentKey"):
            self.assertIn(key, style_doc)
        self.assertNotIn("CandidateFontPreference", style_doc)
        self.assertNotIn("TouchToolbarPreference", style_doc)

        layout_doc = case_block(document_keys, "layout")
        for key in ("KeyboardLayoutPreference.shuangpinKeyHintsDocumentKey",
                    "KeyboardLayoutPreference.quanpinShiftDocumentKey",
                    "KeyboardLayoutPreference.nineKeyFlickThresholdDocumentKey", '"touch_nine_key_precise"',
                    "TouchOneHandedSidePanel.documentKey", '"touch_key_spacing_tenths"',
                    '"touch_row_spacing_tenths"', '"touch_keyboard_height_adjustment"',
                    '"touch_quick_punctuation_symbols"', '"touch_return_to_letters_symbols"'):
            self.assertIn(key, layout_doc)
        # 输入方案与双拼、五笔的键位不在这一组：重置不该悄悄把用户的中文键盘换掉。
        self.assertNotIn("TouchShuangpinLayoutPreference", layout_doc)
        self.assertNotIn("TouchWubiLayoutPreference", layout_doc)
        self.assertNotIn("TouchKeyLayoutStyle", layout_doc)

        candidate_doc = case_block(document_keys, "candidate")
        for key in ("CandidateFontPreference.candidateKey", "CandidateFontPreference.preeditKey",
                    "CandidateFontPreference.scaleKey", "CandidateFontPreference.familyKey",
                    "CandidateFontPreference.englishFamilyKey", '"shuangpin_preedit_uses_raw"',
                    '"shuangpin_preedit_separated"'):
            self.assertIn(key, candidate_doc)
        # 云候选的服务地址和凭据不是这一页的「设置」，重置不能把它们删掉。
        self.assertNotIn("cloud_candidate_provider", candidate_doc)
        self.assertNotIn("TouchToolbarPreference", candidate_doc)

        toolbar_doc = case_block(document_keys, "toolbar")
        self.assertIn("TouchToolbarPreference.key", toolbar_doc)
        self.assertNotIn("CandidateFontPreference", toolbar_doc)

        # 嵌套字段逐项删，同层的其他字段留着：Tab 翻页的其他键和按键音的音量不归这一页。
        self.assertIn('["navigation", "tab"]', document_paths)
        self.assertIn('["plugins", "key_sound", "pack"]', document_paths)
        for path in ('["multilingual_input", "enabled"]', '["multilingual_input", "languages"]',
                     '["mixed_input", "enabled"]', '["mixed_input", "english"]',
                     '["mixed_input", "minimum_prefix"]', '["mixed_input", "first_page_count"]',
                     '["mixed_input", "symbols"]', '["mixed_input", "emoji"]', '["mixed_input", "kaomoji"]',
                     '["word_character", "enabled"]'):
            self.assertIn(path, document_paths)

        style_local = case_block(local_keys, "keyLayout")
        for key in ("KeyboardLayoutPreference.hideLanguageKeyKey", "KeyboardLayoutPreference.hidePunctuationKeyKey",
                    "KeyboardLayoutPreference.hideSymbolKeyKey"):
            self.assertIn(key, style_local)
        self.assertNotIn("glideTypingKey", style_local)

        layout_local = case_block(local_keys, "layout")
        for key in ("KeyboardLayoutPreference.keySpacingKey", "KeyboardLayoutPreference.heightAdjustmentKey",
                    "KeyboardLayoutPreference.glideTypingKey", "KeyboardLayoutPreference.swipeSymbolsKey",
                    "KeyboardLayoutPreference.letterCornerHintsKey", "LetterHoldPreference.enabledKey",
                    "LetterSwipePreference.key", "LetterHoldPreference.key", "BottomKeySwipePreference.key",
                    "KeyboardFeedbackPreference.soundKey", "KeyboardFeedbackPreference.hapticsKey"):
            self.assertIn(key, layout_local)
        self.assertNotIn("hideLanguageKeyKey", layout_local)
        self.assertNotIn("CandidatePageSizePreference", layout_local)

        candidate_local = case_block(local_keys, "candidate")
        for key in ("CloudCandidatePreference.key", "CandidatePageSizePreference.key",
                    "CandidatePanelStylePreference.key", "CandidatePanelChipOpacityPreference.key",
                    "EnglishSuggestionsPreference.enabledKey"):
            self.assertIn(key, candidate_local)
        self.assertNotIn("LetterSwipePreference", candidate_local)

        toolbar_local = case_block(local_keys, "toolbar")
        self.assertIn("TouchToolbarLocalPreference.keys", toolbar_local)
        self.assertNotIn("KeyboardLayoutPreference", toolbar_local)

    def test_nested_removal_leaves_sibling_fields_alone(self):
        removal = member(self.reset, "  private static func remove(")
        self.assertIn("guard path.count > 1 else {", removal)
        self.assertIn("document.removeValue(forKey: head)", removal)
        self.assertIn("guard var child = document[head] as? [String: Any] else { return }", removal)
        self.assertIn("remove(Array(path.dropFirst()), from: &child)", removal)
        self.assertIn("document[head] = child", removal)

    def test_every_section_reloads_after_a_reset(self):
        # 勾选面板是盖在页面上的，关掉时页面不 onAppear：不按 revision 重读就还留着重置前的开关。
        state = STATE.read_text()
        self.assertIn("@Published var resetRevision = 0", state)
        for page in PAGES:
            source = page.read_text()
            self.assertIn(".onChange(of: previewState.resetRevision) { _, _ in", source, page.name)
        # 键盘设置页的底行摘要读 UserDefaults，SwiftUI 发现不了变化，重读时另加一版让摘要重算。
        self.assertIn("bottomSwipeRevision &+= 1", LAYOUT_PAGE.read_text())


if __name__ == "__main__":
    unittest.main()

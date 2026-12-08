#!/usr/bin/env python3
"""iOS「按键布局」设置：键盘页的入口只在本版本至少提供一组时显示（嵌进键盘分段容器时由分段替代，不再重复这一行），入口说明取自 SharedUI 里三端共用的文字、收在标题旁的「?」里；子页顶部是四页共用的预览头（KeyboardPreviewPane，与「标准」不同的键描强调色、自定义的九键符号栏整栏描边），下面一张卡片里先是键面类型胶囊（只有一类时不画），再是等宽样式胶囊和当前样式说明（胶囊行末的「?」）（26 键卡片里还有「符」与「123」互换开关，每张卡片都有「中/英键放在空格左边」开关，开关的说明都在「?」里，9 键卡片里还有「九键左侧符号」导航行），下面是「数字键盘」一组胶囊（说明在组名旁的「?」里，组末是「数字键盘左侧符号」导航行）和顶部数字行开关；两张符号表共用一个编辑页（KeyLayoutStyleTests 与 NineKeySidebarSettingsTests 钉住文字本身、预览的底行和高亮、编辑规则）。"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]
KEYBOARD = ROOT / "platforms/ios/App/Sources/keyboard"
LAYOUT_PAGE = KEYBOARD / "KeyboardLayoutSettingsView.swift"
KEY_LAYOUT_PAGE = KEYBOARD / "KeyboardKeyLayoutSettingsView.swift"
SIDEBAR_EDITOR = KEYBOARD / "NineKeySidebarEditorView.swift"
# 四页共用的预览头和它画的键盘，键面高亮、底行点击和读屏都由这两个文件决定。
PANE = KEYBOARD / "KeyboardPreviewPane.swift"
SKIN = KEYBOARD / "KeyboardSkinPreview.swift"
# 四页共用的预览状态（空格麦克风、候选行示例都在这里）和候选栏页（它拨的开关要当场交给预览）。
STATE = KEYBOARD.parent / "app/KeyboardPreviewState.swift"
CANDIDATE_PAGE = ROOT / "platforms/ios/App/Sources/settings/CandidateOptionsSettingsView.swift"
SETTINGS_DESIGN = ROOT / "platforms/ios/App/Sources/app/SettingsDesign.swift"


def member(source: str, signature: str) -> str:
    """从 `signature` 起到同一类型里下一个成员（两格缩进的声明或文档注释）为止的源码。"""
    start = source.index(signature)
    following = re.search(r"\n  (?:private |@ViewBuilder|///|var |func |init)", source[start + len(signature):])
    return source[start:start + len(signature) + following.start()] if following else source[start:]


class KeyLayoutSettingsContract(unittest.TestCase):
    def setUp(self):
        self.source = KEY_LAYOUT_PAGE.read_text()
        self.body = member(self.source, "  var body: some View {")

    def test_entry_row_is_gated_on_the_offering(self):
        source = LAYOUT_PAGE.read_text()
        # 嵌进键盘分段容器时这一行由分段替代，不再重复；独立打开时仍是入口，且只在本版本提供任一类键面时列。
        gate = source.index("if !embedded && TouchKeyLayoutOffering.edition.offersAnyGroup {")
        link = source.index("NavigationLink(destination: KeyboardKeyLayoutSettingsView())")
        identifier = source.index('.accessibilityIdentifier("keyLayoutSettingsLink")')
        self.assertLess(gate, link)
        # 入口和它上面的分隔线都在条件里：到入口的无障碍标识为止只剩条件块本身没闭合，紧接着闭合。
        block = source[gate:identifier]
        self.assertEqual(block.count("{") - block.count("}"), 1, "the link sits inside the offering check")
        self.assertTrue(source[identifier:].split("\n", 2)[1].strip() == "}", "the offering check closes right after the link")
        self.assertIn("DesignDivider()", block)
        self.assertEqual(source.count("KeyboardKeyLayoutSettingsView()"), 1)

    def test_entry_row_explains_with_the_shared_text(self):
        source = LAYOUT_PAGE.read_text()
        self.assertIn('DesignNavRowLabel(title: "按键布局", info: TouchKeyLayoutOffering.entrySubtitle)', source)

    def test_old_group_list_is_gone(self):
        # 改版前每类一组单选列表、组末一段说明；改版后不再有这些零件。
        for old in ("choiceGroup(", "KeyLayoutRowPreview", "twentySixKeyFooter", "letterGridFooter", "nineKeyFooter"):
            self.assertNotIn(old, self.source, old)

    def test_kind_pills_list_the_offered_kinds_and_start_on_the_current_keyboard(self):
        # 键面类型从页面顶部的独立分段改成样式卡片里的第一行胶囊：同一套等宽画法，只有一类时不画。
        card = member(self.source, "  private func styleCard(")
        self.assertIn("if kindChoices.count > 1, let selected = selectedChoice { kindPills(selected) }", card)
        self.assertLess(card.index("kindPills(selected)"), card.index("stylePills(kind)"))
        picker = member(self.source, "  private func kindPills(")
        self.assertIn("pills(kindChoices, selected: selected, title: \\.title,", picker)
        self.assertIn("identifier: { $0.identifier })", picker)
        # 切胶囊只换预览和样式选项，不写偏好。
        self.assertNotIn("save(", picker)
        self.assertIn("previewState.selectKind(next.kind, grid: next.grid)", picker)
        # 14 键和 18 键分开列（与「中文键盘」里两个方案分开显示一致），共用一套底行样式。
        self.assertIn("if offering.letterGrid { choices.append(contentsOf: [.fourteen, .eighteen]) }", self.source)
        self.assertIn("case .fourteen, .eighteen: .letterGrid", self.source)
        # 类型放在共享状态里，四个分段一起换；初始值按当前键盘那一类，用户点过就不再拨回。
        state = (KEYBOARD.parent / "app/KeyboardPreviewState.swift").read_text()
        self.assertIn("TouchKeyLayoutOffering.edition.initialKind(", state)
        self.assertIn("if !kindPicked {", state)
        self.assertIn("func selectKind(", state)
        self.assertIn("previewState.selectKind(next.kind, grid: next.grid)", self.source)

    def test_style_card_holds_the_kind_and_style_pills_and_the_current_styles_note(self):
        card = member(self.source, "  private func styleCard(")
        kind_pills = card.index("kindPills(selected)")
        pills = card.index("stylePills(kind)")
        note = card.index("if let note = kind.note(style) {")
        self.assertLess(kind_pills, pills)
        self.assertLess(pills, note)
        # 预览不再是卡片里的一块：四页共用页面顶部的 KeyboardPreviewPane，卡片只放选项和开关。
        self.assertNotIn("KeyboardSkinPreview", card)
        # 说明收进胶囊行末的「?」，没有说明的样式不画；读屏说出这是「当前样式」的说明。
        self.assertIn('DesignInfoTip(text: note, subject: "当前样式")', card[note:])
        self.assertIn('.accessibilityIdentifier("keyLayoutStyleNote")', card[note:])
        style_pills = member(self.source, "  private func stylePills(")
        for cases, selected, prefix, key in (
            ("TouchTwentySixKeyStyle", "twentySixKey", "keyLayout26_", "twentySixKey"),
            ("TouchFourteenKeyStyle", "fourteenKey", "keyLayout14_", "fourteenKey"),
            ("TouchNineKeyStyle", "nineKey", "keyLayout9_", "nineKey"),
        ):
            self.assertIn(f"pills({cases}.allCases, selected: style.{selected}, title: \\.title,", style_pills)
            self.assertIn(f'identifier: {{ "{prefix}\\($0.rawValue)" }}) {{ save(TouchKeyLayoutStyle.save({key}: $0)) }}', style_pills)

    def test_pills_share_the_row_equally_without_scrolling(self):
        pills = member(self.source, "  private func pills<Value: Hashable>(")
        self.assertIn("HStack(spacing: 6) {", pills)
        self.assertIn(".frame(maxWidth: .infinity, minHeight: 36)", pills)
        self.assertIn(".minimumScaleFactor(", pills)
        self.assertNotIn("ScrollView", pills)
        self.assertIn(".accessibilityIdentifier(identifier(option))", pills)
        self.assertIn('.accessibilityValue(isSelected ? "已选择" : "未选择")', pills)

    def test_symbol_first_toggle_sits_in_the_twenty_six_key_card_after_the_note(self):
        # #10056：互换开关只在 26 键分段的样式卡片里，排在当前样式说明之后，文字取自三端共用的常量。
        card = member(self.source, "  private func styleCard(")
        note = card.index("if let note = kind.note(style) {")
        gate = card.index("if kind == .twentySixKey {")
        self.assertLess(note, gate)
        toggle = card[gate:]
        self.assertIn("DesignToggleRow(title: TouchKeyLayoutOffering.symbolFirstTitle, info: TouchKeyLayoutOffering.symbolFirstSubtitle,", toggle)
        self.assertIn("isOn: Binding(get: { style.symbolFirst }, set: { save(TouchKeyLayoutStyle.save(symbolFirst: $0)) }))", toggle)
        self.assertIn('.accessibilityIdentifier("keyLayoutSymbolFirstToggle")', toggle)
        self.assertEqual(self.source.count("TouchKeyLayoutOffering.symbolFirstTitle"), 1, "one toggle, only in the 26-key card")

    def test_language_left_toggle_sits_in_every_card_after_the_other_toggles(self):
        # #10228：「中/英键放在空格左边」在每个分段的样式卡片里，不按分段设条件；26 键里排在「符」与「123」互换之后，文字取自三端共用的常量，打开写 left、关上写 right。
        card = member(self.source, "  private func styleCard(")
        note = card.index("if let note = kind.note(style) {")
        symbol_first = card.index("TouchKeyLayoutOffering.symbolFirstTitle")
        toggle = card.index("DesignToggleRow(title: TouchKeyLayoutOffering.languageLeftTitle, info: TouchKeyLayoutOffering.languageLeftSubtitle,")
        self.assertLess(note, toggle)
        self.assertLess(symbol_first, toggle)
        # 互换开关的条件块在中/英开关之前就闭合了：中/英开关不在 `if kind == .twentySixKey` 里。
        gated = card[card.index("if kind == .twentySixKey {"):toggle]
        self.assertEqual(gated.count("{") - gated.count("}"), 0, "the language toggle is shown on every kind")
        self.assertIn("isOn: Binding(get: { style.languageKeySide == .left },", card[toggle:])
        self.assertIn("set: { save(TouchKeyLayoutStyle.save(languageKeySide: $0 ? .left : .right)) }))", card[toggle:])
        self.assertIn('.accessibilityIdentifier("keyLayoutLanguageLeftSwitch")', card[toggle:])
        self.assertEqual(self.source.count("TouchKeyLayoutOffering.languageLeftTitle"), 1, "one toggle, in the shared card")

    def test_hide_symbol_toggle_only_shows_on_twenty_six_key_styles_that_draw_symbols(self):
        # 「隐藏符号键盘」只对底行带 符 的 26 键样式有意义（标准和逗号句号），条件和偏好都写在本机。
        card = member(self.source, "  private func styleCard(")
        gate = card.index("if kind == .twentySixKey && style.twentySixKey.drawsSymbols {")
        toggle = card[gate:]
        self.assertIn("DesignToggleRow(title: TouchKeyLayoutOffering.hideSymbolTitle, info: TouchKeyLayoutOffering.hideSymbolSubtitle,", toggle)
        self.assertIn("KeyboardLayoutPreference.hideSymbolKey = enabled", toggle)
        self.assertIn('.accessibilityIdentifier("keyLayoutHideSymbolSwitch")', toggle)
        self.assertEqual(self.source.count("TouchKeyLayoutOffering.hideSymbolTitle"), 1, "one toggle, 26-key cards with 符")
        # 预览和读偏好都跟着这个开关走：页面把新值同时写进共享状态，预览头把它交给共用的键盘预览。
        self.assertIn("previewState.hidesSymbol = enabled", self.source)
        self.assertIn("hidesSymbolKey = KeyboardLayoutPreference.hideSymbolKey", self.source)

    def test_number_pad_group_uses_the_same_pills_below_the_style_card(self):
        # #10056：「数字键盘」一组有入口就列，在样式卡片和顶部数字行开关之间；选项是同一套等宽胶囊，说明收在组名旁的「?」里，不画预览。
        gate = self.body.index("if offering.offersAnyGroup { numberPadGroup }")
        self.assertLess(self.body.index("styleCard(kind)"), gate)
        self.assertLess(gate, self.body.index("if offering.numberRow {"))
        group = member(self.source, "  private var numberPadGroup: some View {")
        self.assertIn("DesignGroup(title: TouchKeyLayoutOffering.numberPadTitle, info: TouchKeyLayoutOffering.numberPadFooter) {", group)
        self.assertIn("pills(TouchNumberPadSpace.allCases, selected: style.numberPadSpace, title: \\.title,", group)
        self.assertIn('identifier: { "keyLayoutNumberPad_\\($0.rawValue)" }) { save(TouchKeyLayoutStyle.save(numberPadSpace: $0)) }', group)
        self.assertEqual(self.source.count("TouchKeyLayoutOffering.numberPadFooter"), 1, "the note is only behind the group's 「?」")
        self.assertNotIn("KeyboardSkinPreview", group)

    def test_nine_key_card_lists_the_letter_sidebar_row_after_the_note(self):
        # #10223：「九键左侧符号」是 9 键分段卡片里说明之后的一行，与 26 键卡片的互换开关同一种写法。
        card = member(self.source, "  private func styleCard(")
        note = card.index("if let note = kind.note(style) {")
        gate = card.index("if kind == .nineKey {")
        self.assertLess(note, gate)
        self.assertIn("DesignDivider()\n        sidebarLink(.letter)", card[gate:])
        self.assertEqual(self.source.count("sidebarLink(.letter)"), 1)

    def test_number_pad_group_ends_with_the_digit_sidebar_row(self):
        group = member(self.source, "  private var numberPadGroup: some View {")
        pills = group.index("pills(TouchNumberPadSpace.allCases,")
        link = group.index("sidebarLink(.digit)")
        self.assertLess(pills, link)
        self.assertEqual(self.source.count("sidebarLink(.digit)"), 1)

    def test_sidebar_rows_open_the_editor_with_the_summary(self):
        link = member(self.source, "  private func sidebarLink(")
        self.assertIn("NavigationLink(destination: NineKeySidebarEditorView(table: table)) {", link)
        self.assertIn("DesignNavRowLabel(title: table.title, value: NineKeySidebar.summary(style.sidebarSymbols(table)))", link)
        self.assertIn(".buttonStyle(PressFillButtonStyle())", link)
        self.assertIn('.accessibilityIdentifier("keyLayoutSidebar_\\(table.rawValue)")', link)

    def test_nine_key_preview_highlights_a_custom_sidebar(self):
        # 9 键左侧符号栏用了自定义符号表时整栏描强调色：页面把 kind.highlightsSidebar(style) 交给共用预览头，
        # 键盘预览按九键字母层的符号表逐格描；底行「与标准不同」的键同样从这一页传进去。
        self.assertIn("highlightedSlots: kind.highlightedSlots(style).union(hiddenSharesHighlight(kind)),", self.source)
        self.assertIn("highlightsSidebar: kind.highlightsSidebar(style),", self.source)
        pane = PANE.read_text()
        self.assertIn("highlightsSidebar: highlightsSidebar,", pane)
        skin = SKIN.read_text()
        self.assertIn("nineKeySidebar(layer.nineKeySidebar)", skin)
        self.assertIn("if highlightsSidebar {", skin)
        self.assertNotIn("TypingKeyHeatmap.nineKeySidebar(", skin)

    def test_sidebar_editor_saves_one_table_and_draws_no_preview(self):
        editor = SIDEBAR_EDITOR.read_text()
        self.assertIn("Text(table.note)", editor)
        self.assertIn(".onDelete { draft.remove(at: $0) }", editor)
        self.assertIn(".onMove { draft.move(from: $0, to: $1) }", editor)
        self.assertIn("ForEach(draft.addable, id: \\.self)", editor)
        self.assertIn("draft.restoreDefaults()", editor)
        self.assertIn(".disabled(!draft.canSave)", editor)
        self.assertIn("TouchKeyLayoutStyle.save(sidebar: draft.symbols, table: table)", editor)
        self.assertIn("SettingsSaveFailure.message", editor)
        self.assertIn(".navigationTitle(table.title)", editor)
        self.assertNotIn("KeyboardSkinPreview", editor)
        self.assertNotIn("updateSharedPreferences", editor, "the editor writes only through TouchKeyLayoutStyle.save")

    def test_settings_search_finds_both_sidebar_rows(self):
        layout = next(line for line in SETTINGS_DESIGN.read_text().splitlines() if "case .layout: return [" in line)
        self.assertIn("NineKeySidebar.letterTitle", layout)
        self.assertIn("NineKeySidebar.digitTitle", layout)

    def test_number_row_toggle_closes_the_page(self):
        rows = self.body[self.body.index("if offering.numberRow {"):]
        self.assertIn('DesignToggleRow(title: "顶部数字行", info: TouchKeyLayoutOffering.numberRowSubtitle,', rows)
        self.assertIn("save(TouchKeyLayoutStyle.save(numberRow: $0))", rows)
        self.assertIn('.accessibilityIdentifier("keyLayoutNumberRowToggle")', rows)

    def test_preview_is_one_accessibility_element_with_a_spoken_label(self):
        # 预览由四页共用的 KeyboardSkinPreview 画：整块是一个无障碍元素，读屏只读一句「…完整键盘预览」，
        # 里面的每个键都不单独进树。整块带一个标识给 UI 测试拖动和点按用，键上没有任何标识。
        skin = SKIN.read_text()
        body = member(skin, "  var body: some View {")
        self.assertIn(".accessibilityElement(children: .ignore)", body)
        self.assertIn('.accessibilityLabel("\\(skin.title)，\\(layoutTitle)完整键盘预览")', body)
        self.assertIn('.accessibilityIdentifier("fullKeyboardSkinPreview")', body)
        self.assertEqual(skin.count(".accessibilityIdentifier("), 1, "the keys carry no identifiers")


class LetterSwipePreviewContract(unittest.TestCase):
    """字母键上下滑：从独立列表页改成点「按键布局」页预览图里的字母键弹出底部 Sheet；默认只标角标，被改过动作的键额外标动作徽标，预览图不画双拼提示。"""

    def setUp(self):
        self.source = LAYOUT_PAGE.read_text()

    def test_the_list_page_is_gone(self):
        # 旧的独立「字母键上下滑」列表页和它的行、入口一并删除，交互收进预览图。
        for old in ("LetterSwipeSettingsView", "LetterSwipeRowView", "letterSwipeSettingsLabel",
                    'NavigationLink(destination: LetterSwipeSettingsView())'):
            self.assertNotIn(old, self.source, old)

    def test_preview_keys_tap_opens_the_editor_sheet(self):
        # 预览图把每键徽标和点击回调交给 KeyboardSkinPreview，点字母键设一个编辑目标。
        self.assertIn("onLetterTap: letterSwipeEditable ? { editingLetter = .letter($0) } : nil,", self.source)
        pane = PANE.read_text()
        self.assertIn("bottomHints: state.letterBottomHints,", pane)
        self.assertIn(".sheet(item: $editingLetter, onDismiss: { previewState.refreshBottomHints() })", self.source)
        self.assertIn("LetterSwipeKeyEditorSheet(target: target)", self.source)
        self.assertIn("private struct LetterSwipeSheetTarget: Identifiable", self.source)
        self.assertIn("private struct LetterSwipeKeyEditorSheet: View", self.source)

    def test_letter_grid_keys_open_their_own_editor(self):
        # 14/18 键也能点开逐键设置：预览里字母键可点（分词键和 ⌫ 不可），Sheet 按 `gestureKey` 存，
        # 上滑默认角标、下滑默认无、长按默认空，与 26 键同一条回落规则。
        self.assertIn("onLetterGridTap: letterGridEditable ? { editingLetter = .grid($0) } : nil,", self.source)
        editable = member(self.source, "  private var letterGridEditable: Bool {")
        self.assertIn("(swipeSymbols || letterHold) && previewState.visibleLetterGrid != nil", editable)
        target = member(self.source, "  static func grid(_ key: FourteenKeyLayout.Key)")
        self.assertIn("preferenceKey: key.gestureKey", target)
        self.assertIn("symbol: key.cornerHint", target)
        self.assertIn("defaultHold: []", target)
        pane = PANE.read_text()
        self.assertIn("var onLetterGridTap: ((FourteenKeyLayout.Key) -> Void)? = nil", pane)
        self.assertIn("onLetterGridTap: onLetterGridTap,", pane)
        skin = SKIN.read_text()
        self.assertIn("var onLetterGridTap: ((FourteenKeyLayout.Key) -> Void)? = nil", skin)
        self.assertIn("cell.contentShape(Rectangle()).onTapGesture { onLetterGridTap(keys[letterIndex]) }", skin)
        layout = (ROOT / "platforms/ios/KeyboardExtension/Sources/input/FourteenKeyLayout.swift").read_text()
        self.assertIn(
            'var gestureKey: String { "\\(grid == .eighteenKey ? "eighteen" : "fourteen"):\\(letters)" }', layout)

    def test_editing_letter_is_ringed_in_the_preview(self):
        # 点开某个键的设置 Sheet 后，预览键盘在那一键外面描一圈强调色，别让人猜下面那张表说的是哪个键。
        # 26 键传小写字母，14/18 键传 `gestureKey`，两者在预览里都比对同一个 `highlightedLetter`。
        self.assertIn("highlightedLetter: editingLetter?.preferenceKey,", self.source)
        pane = PANE.read_text()
        self.assertIn("var highlightedLetter: String? = nil", pane)
        self.assertIn("highlightedLetter: highlightedLetter,", pane)
        skin = SKIN.read_text()
        self.assertIn("var highlightedLetter: String? = nil", skin)
        self.assertIn("highlighted: lower == highlightedLetter)", skin)
        self.assertIn("editingRing(!isEdge && keys[letterIndex].gestureKey == highlightedLetter)", skin)
        ring = member(skin, "  private func editingRing(")
        self.assertIn("RoundedRectangle(cornerRadius: skin.cornerRadius, style: .continuous)", ring)
        self.assertIn(".inset(by: -2)", ring)
        self.assertIn(".strokeBorder(MetasequoiaTheme.accent, lineWidth: 2)", ring)

    def test_editing_bottom_key_is_ringed_in_the_preview(self):
        # 底行那几个能配上下滑的键（空格、中/英、符、表情、回车、标点、句号）点开后同样描一圈；
        # 九键的底行两端（符和右侧大回车）不在 bottomRow 里，单独叠了这一圈。
        self.assertIn("editingBottomKey: editingBottomKey)", self.source)
        pane = PANE.read_text()
        self.assertIn("var editingBottomKey: BottomKeySwipeKey? = nil", pane)
        self.assertIn("editingSlot: editingBottomKey.map { slot(for: $0) },", pane)
        reverse = member(pane, "  private func slot(for key: BottomKeySwipeKey)")
        for key, slot in [("space", "space"), ("language", "language"), ("symbols", "symbols"),
                          ("emoji", "emoji"), ("enter", "returnKey"), ("punctuation", "comma"),
                          ("period", "period")]:
            self.assertIn(f"case .{key}: .{slot}", reverse)
        skin = SKIN.read_text()
        self.assertIn("var editingSlot: TouchBottomRowLayout.Slot? = nil", skin)
        self.assertIn("editingRing(key.slot == editingSlot)", skin)
        self.assertIn("editingRing(symbols.slot == editingSlot)", skin)
        self.assertIn("editingRing(enter.slot == editingSlot)", skin)

    def test_preview_bottom_keys_tap_opens_the_bottom_editor(self):
        # 预览图的底行也能点：空格、中/英、符、表情、回车、逗号、句号各打开自己那一行；
        # 123、地球和 0 不是可配的底行键，点了不响应。预览图报的是底行槽位，
        # 槽位到可配按键的映射在共用预览头里，四页点同一套键都进同一个编辑页。
        self.assertIn("onBottomKeyTap: { editingBottomKey = $0 },", self.source)
        self.assertIn("BottomKeySwipeEditorSheet(key: key)", self.source)
        mapping = member(PANE.read_text(), "  private func bottomSwipeKey(for slot: TouchBottomRowLayout.Slot)")
        for slot, key in [("space", "space"), ("language", "language"), ("symbols", "symbols"),
                          ("emoji", "emoji"), ("returnKey", "enter"), ("comma", "punctuation"),
                          ("period", "period")]:
            self.assertIn(f"case .{slot}: return .{key}", mapping)
        self.assertIn("case .layer, .globe, .zero: return nil", mapping)

    def test_keys_tap_only_offered_on_twenty_six_key_with_a_gesture_on(self):
        # 滑动总开关关掉、但「长按弹出选项」开着时，逐键编辑页仍要有入口，否则长按清单改不了。
        editable = member(self.source, "  private var letterSwipeEditable: Bool {")
        self.assertIn("(swipeSymbols || letterHold) && letterGrid == nil && !nineKey", editable)

    def test_hold_options_toggle_and_per_key_editor(self):
        self.assertIn('DesignToggleRow(title: "长按弹出选项"', self.source)
        self.assertIn('.accessibilityIdentifier("appLetterHoldOptionsSwitch")', self.source)
        self.assertIn("LetterHoldPreference.enabled = enabled", self.source)
        self.assertIn("LetterHoldPreference.set(options, key: target.preferenceKey)", self.source)
        self.assertIn('accessibilityIdentifier("letterHoldOptionsField")', self.source)
        self.assertIn('accessibilityIdentifier("letterHoldSaveOptions")', self.source)

    def test_bottom_hints_follow_the_keyboard_rules(self):
        # 字母键底部那一行与键盘一致：双拼键位提示优先，其次下滑动作短名；角标键不再写一次。
        # 提示存在共享状态里，改完动作、拨开关后四页的预览当场刷新。
        state = (KEYBOARD.parent / "app/KeyboardPreviewState.swift").read_text()
        self.assertIn("@Published var letterBottomHints: [String: String] = [:]", state)
        refresh = member(state, "  func refreshBottomHints() {")
        self.assertIn("let hints = shuangpinHintsEnabled && !nineKey && visibleLetterGrid == nil ? shuangpinHints : [:]", refresh)
        self.assertIn("if let hint = hints[letter.uppercased()], !hint.isEmpty {", refresh)
        self.assertIn("guard letterSwipeHint, swipeSymbols else { continue }", refresh)
        self.assertIn("LetterSwipePreference.stored(letter: letter, direction: .down)", refresh)
        self.assertIn("guard binding.isActive, binding.action != .symbol else { continue }", refresh)
        self.assertIn("letterBottomHints = bottom", refresh)
        self.assertIn("onDismiss: { previewState.refreshBottomHints() }", self.source)

    def test_hidden_keys_highlight_the_space(self):
        # 三个「隐藏…」开关把份额并进空格，空格因此与标准不同：描一圈强调色，与「长空格」同一画法。
        highlight = member(KEY_LAYOUT_PAGE.read_text(), "  private func hiddenSharesHighlight(")
        self.assertIn("return hidesLanguageKey || hidesPunctuation || hidesSymbol ? [.space] : []", highlight)
        self.assertIn("return hidesLanguageKey ? [.space] : []", highlight)
        self.assertIn("case .nineKey:", highlight)

    def test_preview_draws_shuangpin_hints_before_swipe_hints(self):
        # 四个分段画同一张键盘：形态、样式、隐藏项、角标和底部提示都由共享状态给，这一页只传交互。
        preview = member(self.source, "  private var preview: some View {")
        self.assertIn("state: previewState,", preview)
        self.assertIn("onLetterTap:", preview)
        pane = PANE.read_text()
        self.assertIn("letterCornerHints: state.letterCornerHints, bottomHints: state.letterBottomHints,", pane)
        self.assertIn("preeditFontSize: state.preeditFontSize,", pane)
        skin = SKIN.read_text()
        # 双拼提示和下滑短名占同一行，由状态先算好；角标只按「显示字母键角标」画。
        self.assertIn("let hint = letterCornerHints", skin)
        self.assertIn("bottomHint: bottomHints?[lower]", skin)

    def test_letter_grid_preview_draws_each_keys_own_corner_hint(self):
        # 14/18 键的角标不能借 26 键的 LetterHintSymbols：每键有自己的一张表（14 键 QW→;、18 键 Q→;），
        # 和键盘一样只按「显示字母键角标」画；第三排两端的分词键和 ⌫ 不是字母键，不画。
        row = member(SKIN.read_text(), "  private func letterGridPreviewRow(")
        self.assertIn("let cornerHint = !isEdge && letterCornerHints ? keys[letterIndex].cornerHint : nil", row)
        self.assertIn("key(face, function: isEdge, hint: cornerHint, letterSpacing:", row)

    def test_swipe_direction_offers_up_down_and_both(self):
        # 「滑动方向」三个选项：上滑、下滑、上滑+下滑（.both）；说明整合了点预览图设动作的提示。
        group = member(self.source, "  private var gestureGroup: some View {")
        self.assertIn('DesignOption(title: "上滑"', group)
        self.assertIn('DesignOption(title: "下滑"', group)
        self.assertIn('DesignOption(title: "上滑+下滑"', group)
        self.assertIn("SwipeDirection.both", group)
        # 点预览图设动作的说明收进「滑动方向」的 info，不再单独占一行。
        self.assertIn("点上方预览图里的字母键", group)
        self.assertNotIn("letterSwipeHintRow", self.source)
        self.assertNotIn('title: "每键上下滑"', self.source)

    def test_editor_sheet_opens_half_height(self):
        # 单手操作：编辑面板以半屏（.medium）打开，拖动指示条可以拉到全屏；填自定义文本时键盘占掉下半屏，
        # 面板自动升到 .large，输入框不被压在键盘下面，收起键盘再回到半屏。
        sheet = self.source[self.source.index("private struct LetterSwipeKeyEditorSheet: View"):]
        self.assertIn("@State private var detent: PresentationDetent = .medium", sheet)
        self.assertIn(".presentationDetents([.medium, .large], selection: $detent)", sheet)
        self.assertIn(".presentationDragIndicator(.visible)", sheet)
        self.assertIn(".onChange(of: typing) { _, focused in detent = focused ? .large : .medium }", sheet)
        self.assertIn(".focused($typing)", sheet)


class NineKeyFlickSettingsContract(unittest.TestCase):
    """九键 flick 设置：三端共享阈值，数字改由长按输入。"""

    def setUp(self):
        self.source = LAYOUT_PAGE.read_text()
        self.group = member(self.source, "  private var gestureGroup: some View {")

    def test_threshold_row_is_after_letter_hints_and_uses_shared_range(self):
        hints = self.group.index('DesignToggleRow(title: "显示字母键角标"')
        threshold = self.group.index('InlineSliderRow(title: "九键 flick 阈值"')
        self.assertLess(hints, threshold)
        row = self.group[threshold:self.group.index('DesignToggleRow(title: "滑行输入"', threshold)]
        self.assertIn('KeyboardLayoutPreference.nineKeyFlickThresholdRange', row)
        self.assertIn('KeyboardLayoutPreference.nineKeyFlickThresholdStep', row)
        self.assertIn('identifier: "appNineKeyFlickThreshold"', row)
        self.assertIn('saveNineKeyFlickThreshold()', row)

    def test_threshold_is_offered_only_with_nine_key(self):
        self.assertIn("static var offersNineKeyFlick: Bool { ChineseInputScheme.nineKey.isOfferedByEdition }", self.source)

    def test_threshold_preference_contract(self):
        source = (ROOT / "platforms/ios/SharedUI/preferences/KeyboardLayoutPreference.swift").read_text()
        self.assertIn('static let nineKeyFlickThresholdDocumentKey = "touch_nine_key_flick_threshold"', source)
        self.assertIn('static let nineKeyFlickThresholdDefault: Double = 24', source)
        self.assertIn('static let nineKeyFlickThresholdRange: ClosedRange<Double> = 14...48', source)
        self.assertIn('static let nineKeyFlickThresholdStep: Double = 2', source)
        self.assertIn('static func saveNineKeyFlickThreshold(', source)

    def test_old_numeric_swipe_row_is_absent(self):
        self.assertNotIn('DesignSelectRow(title: NineKeySwipeDigits.title', self.group)
        self.assertNotIn('touch_nine_key_swipe_digits', self.source)


class NineKeyFlickKeyboardContract(unittest.TestCase):
    """键盘九键字母层接入四向 flick；数字入口只保留长按。"""

    def setUp(self):
        self.source = (ROOT / "platforms/ios/KeyboardExtension/Sources/keyboard/KeyboardViewController.swift").read_text()

    def test_grid_keys_are_wired(self):
        layout = member(self.source, "  private func makeNineKeyLayout() -> UIView {")
        for line in ("key.nineKeyFlickLetters = letters?.lowercased()", "key.nineKeyFlickThreshold =",
                     "key.onNineKeyFlick =", "self.commitNineKeyHoldOption(character)"):
            self.assertIn(line, layout)

    def test_flick_maps_up_left_right_and_uses_long_press_for_digits(self):
        policy = (ROOT / "platforms/ios/KeyboardExtension/Sources/input/LetterHintTable.swift").read_text()
        self.assertIn("enum NineKeyFlickPolicy", policy)
        self.assertIn("index = 0", policy)
        self.assertIn("index = dx < 0 ? 1 : 2", policy)
        self.assertIn("static let threshold: CGFloat = 24", policy)
        self.assertIn("static let nineKeyHoldDuration: TimeInterval = 0.5", self.source)

    def test_document_refreshes_threshold(self):
        self.assertIn("KeyboardLayoutPreference.mirrorNineKeyFlickThreshold(session.sharedPreferences)", self.source)
        self.assertIn("nineKeyFlickThreshold = CGFloat(KeyboardLayoutPreference.nineKeyFlickThreshold)", self.source)
        self.assertNotIn("NineKeySwipeDigits.mirror(", self.source)



class SharedPreviewContract(unittest.TestCase):
    """键盘页四个分段画同一张键盘：形态、样式、隐藏项和字母键徽标都由 `KeyboardPreviewState` 给，
    页面只能传顶栏和交互。唯一的不同是候选栏那一段的顶栏画候选词行，其余三段画工具栏图标。
    四页一样大、按键一样，切分段时预览不会跳。"""

    def setUp(self):
        self.pane = PANE.read_text()

    def test_the_pane_takes_only_the_strip_and_interactions(self):
        # 形态类参数一旦回到预览头，各页又能各画各的；这里钉住它只收顶栏、点键回调和描边。
        declaration = self.pane[:self.pane.index("var body: some View {")]
        self.assertIn("@ObservedObject var state: KeyboardPreviewState", declaration)
        self.assertIn("let topStrip: KeyboardPreviewTopStrip", declaration)
        for gone in ("var skin:", "var nineKey:", "var letterGrid:", "var keyLayout:",
                     "var hidesLanguage", "var hidesPunctuation", "var hidesSymbol",
                     "var letterBadges:", "var candidateFontSize:", "var nineKeyZero"):
            self.assertNotIn(gone, declaration, gone)

    def test_every_tab_reads_the_shared_state_and_only_swaps_the_strip(self):
        for name in ("KeyboardLayoutSettingsView", "KeyboardKeyLayoutSettingsView", "KeyboardToolbarSettingsView"):
            page = (KEYBOARD / f"{name}.swift").read_text()
            self.assertIn("state: previewState,", page, name)
            self.assertIn("previewState.toolbarItems.map { .toolbar($0) } ?? .reserved", page, name)
        tabs = (KEYBOARD / "KeyboardSettingsTabsView.swift").read_text()
        self.assertIn("state: previewState, topStrip: .candidates,", tabs)

    def test_candidate_strip_matches_the_toolbar_and_keeps_the_device_bottom(self):
        # 候选行变体在键盘页也画主屏指示条和「方案名 + 回车图标」的底行，顶栏和工具栏行一样高；
        # 皮肤缩略图仍按设计稿的 32 和「空格 / 换行」，不传 `fullDeviceBottom` 就不变。
        skin = SKIN.read_text()
        self.assertIn("private var drawsHomeIndicator: Bool { fullDeviceBottom || topStrip != .candidates }", skin)
        self.assertIn("case .candidates: fullDeviceBottom ? Self.toolbarStripHeight : Self.candidateStripHeight", skin)
        self.assertIn("fillsWidth: fullDeviceBottom", skin)
        self.assertIn("fullDeviceBottom: true", self.pane)

    def test_keyboard_page_hides_the_tab_bar(self):
        # 键盘页是二级页：进来就收起底部标签栏，把纵向空间让给预览和表单，返回时系统恢复。
        tabs = (KEYBOARD / "KeyboardSettingsTabsView.swift").read_text()
        self.assertIn(".toolbar(.hidden, for: .tabBar)", tabs)

    def test_nine_key_grid_follows_the_current_scheme(self):
        # 九宫格不是只有字母一种脸：九键双拼印数字加这一键的声母、韵母，笔画印六个笔画字形。
        # 按当前方案算，不看「布局样式」点了哪一类胶囊——从别的方案点开 9 键仍是通用的字母九宫格。
        state = STATE.read_text()
        self.assertIn("enum KeyboardNineKeyFaces: Equatable", state)
        faces = member(state, "  var nineKeyFaces: KeyboardNineKeyFaces {")
        self.assertIn("if scheme.isStroke { return .strokes }", faces)
        self.assertIn("if scheme == .nineKeyShuangpin { return .digits(nineKeyHints) }", faces)
        self.assertIn("return .letters", faces)
        # 短名和键盘取键面用同一张表（`compactHint`）；表没取到时为空，键面退回只印数字。
        self.assertIn("nineKeyHints = Self.nineKeyHints(for: scheme, document: document)",
                      member(state, "  func reload() {"))
        hints = member(state, "  static func nineKeyHints(")
        self.assertIn("guard scheme == .nineKeyShuangpin else { return [:] }", hints)
        self.assertIn("NineKeyShuangpinLayout.current(in: document)", hints)
        self.assertIn("$0[$1.key] = $1.compactHint", hints)
        self.assertIn("nineKeyFaces: state.nineKeyFaces", self.pane)
        skin = SKIN.read_text()
        self.assertIn("var nineKeyFaces: KeyboardNineKeyFaces = .letters", skin)
        grid = member(skin, "  private var nineKeyGrid: some View {")
        for piece in ("case .strokes:", "StrokeKeyLayout.rows", "case .digits(let hints):",
                      "nineKeyDigit(digit, hint: hints[digit])", "case .letters:",
                      'row(["@#", "ABC", "DEF"])'):
            self.assertIn(piece, grid, piece)
        # 笔画没有音节可分，右列中间那一格在键盘上是「重输」而不是「分词」。
        control = member(skin, "  private func nineKeyControlFace(")
        self.assertIn("guard case .strokes = nineKeyFaces, index == count / 2 else { return title }", control)
        self.assertIn('return "重输"', control)
        # 笔画键的字形和名字取自键盘那张表，不在这里另抄一份；设置 App 因此要编入它。
        self.assertIn("- input/StrokeKeyLayout.swift", (ROOT / "platforms/ios/project.yml").read_text())

    def test_space_voice_toggle_hides_the_mic_in_the_preview(self):
        # 「长按空格语音输入」拨一下就影响预览：关掉后空格只剩方案短名，与键盘的 `spaceKeyFace` 一致。
        toggle = member(LAYOUT_PAGE.read_text(), '      DesignToggleRow(title: "长按空格语音输入",')
        self.assertIn("previewState.spaceVoice = enabled", toggle)
        state = STATE.read_text()
        self.assertIn("@Published var spaceVoice = KeyboardLayoutPreference.spaceVoice", state)
        self.assertIn("spaceVoice = KeyboardLayoutPreference.spaceVoice", member(state, "  func reload() {"))
        self.assertIn("showsSpaceVoice: state.spaceVoice", self.pane)
        skin = SKIN.read_text()
        space = skin[skin.index("    case .space:"):]
        self.assertIn('if showsSpaceVoice { Image(systemName: "mic.fill")', space)

    def test_preedit_sample_follows_the_two_shuangpin_switches(self):
        # 「双拼显示原始按键」开着时编码串画按下的键（自然码 nimf），再开「按音节分隔」就加 `'`；
        # 全拼、五笔和关掉原始按键时仍是完整拼音。
        sample = member(STATE.read_text(), "  var preeditSample: String {")
        self.assertIn('guard preeditUsesRaw, shuangpin else { return "ni hao" }', sample)
        self.assertIn('return preeditSeparated ? "ni\'mf" : "nimf"', sample)
        self.assertIn("preeditText: state.preeditSample", self.pane)
        skin = SKIN.read_text()
        self.assertIn("Text(preeditText).font(preeditFont)", skin)
        self.assertNotIn('Text("ni hao").font(preeditFont)', skin)

    def test_candidate_extras_demo_cloud_and_mixed_input(self):
        # 云候选和混输的符号、emoji、颜文字按键盘给候选排序的顺序排在中文候选后面；
        # 混输总开关关着时只剩云候选，与候选栏页把三行变灰的规则一致。
        extras = member(STATE.read_text(), "  var candidateExtras: [KeyboardCandidateExtra] {")
        self.assertIn("var extras: [KeyboardCandidateExtra] = cloudCandidates ? [.cloud] : []", extras)
        self.assertIn("guard mixedEnabled else { return extras }", extras)
        self.assertIn("if mixedSymbols { extras.append(.symbol) }", extras)
        self.assertIn("if mixedEmoji { extras.append(.emoji) }", extras)
        self.assertIn("if mixedKaomoji { extras.append(.kaomoji) }", extras)
        self.assertIn("candidateExtras: state.candidateExtras", self.pane)
        extra = member(SKIN.read_text(), "  private func candidateExtra(")
        for piece in ('Text("云候选")', 'Text("±")', 'Text("😀")', 'Text("(๑•̀ㅂ•́)و")'):
            self.assertIn(piece, extra)

    def test_candidate_page_hands_its_switches_to_the_preview(self):
        # 候选栏页拨的每一项都要当场写进共享状态：只写偏好的话，上方那张键盘预览要等下次进页面才变。
        page = CANDIDATE_PAGE.read_text()
        self.assertIn("isOn: previewing($cloudCandidates) { previewState.cloudCandidates = $0 }", page)
        for field in ("preeditUsesRaw", "preeditSeparated", "mixedEnabled", "mixedSymbols",
                      "mixedEmoji", "mixedKaomoji"):
            self.assertIn(f"previewState.{field} = $0", page, field)
        # 回到前台或重置后按文档重读一遍，预览不会停在旧开关上。
        for field, local in (("preeditUsesRaw", "shuangpinRaw"), ("mixedSymbols", "symbols"),
                             ("mixedEmoji", "emoji"), ("mixedKaomoji", "kaomoji")):
            self.assertIn(f"previewState.{field} = {local}", page, field)

    def test_canvas_sizes_by_width_so_all_four_pages_are_equally_wide(self):
        # 纵向空间在四页不一样，交给 aspectRatio 会让同一张键盘在四页宽窄不同；键盘页按宽度定大小。
        canvas = (KEYBOARD / "KeyboardPreviewCanvas.swift").read_text()
        self.assertIn("WidthDrivenRatioLayout", canvas)
        self.assertIn("let width = proposal.width ?? 390", canvas)
        self.assertIn("CGSize(width: width, height: width / ratio)", canvas)


class ToolbarVisibilityContract(unittest.TestCase):
    def setUp(self):
        self.page = (KEYBOARD / "KeyboardToolbarSettingsView.swift").read_text()
        self.reset = (KEYBOARD / "KeyboardSettingsReset.swift").read_text()

    def test_display_mode_picker_is_replaced_by_a_switch(self):
        # 「显示方式」下拉在两态下都得多点一次才能看出含义，改成开关：开 = 显示、关 = 隐藏。
        self.assertNotIn("DesignSelectRow", self.page)
        self.assertNotIn("displayModes", self.page)
        self.assertNotIn("appToolbarDisplayMode", self.page)
        toggle = member(self.page, '      DesignToggleRow(title: "显示工具栏按钮"')
        self.assertIn("Binding(get: { !hidden }, set: { enabled in", toggle)
        self.assertIn("TouchToolbarLocalPreference.hidden = !enabled", toggle)
        self.assertIn("hidden = !enabled", toggle)
        self.assertIn(".accessibilityIdentifier(\"appToolbarShownToggle\")", toggle)

    def test_footer_is_fixed_and_states_both_sides(self):
        # 说明文字固定显示，不随开关有无：把打开和关闭各看到什么写在同一句里。
        footer = member(self.page, "  private static let visibilityFooter =")
        self.assertIn('"开启时，显示下方启用的按钮；关闭时，隐藏工具栏按钮，iOS 保留顶栏高度，输入时显示候选项。"', footer)
        self.assertIn('footer: Self.visibilityFooter', self.page)
        self.assertNotIn("rowHidden", self.page)

    def test_buttons_group_is_greyed_when_switch_is_off(self):
        # 关掉总开关后下方按钮不可用、整组置灰；开关开着时照常可点。
        group = self.page[self.page.index('DesignGroup(title: "按钮"'):]
        self.assertIn(".disabled(hidden)", group)
        self.assertIn(".opacity(hidden ? 0.5 : 1)", group)

    def test_reset_includes_the_visibility_switch(self):
        # 工具栏这一组重置时连同显示开关一起还原：开关用的 hiddenKey 就在 TouchToolbarLocalPreference.keys 里。
        local = member(self.reset, "    case .toolbar:\n      return TouchToolbarLocalPreference.keys")
        self.assertIn("return TouchToolbarLocalPreference.keys", local)
        self.assertIn('"显示工具栏按钮开关和工具栏上的按钮"', self.reset)
        preference = (KEYBOARD.parents[2] / "SharedUI/preferences/TouchToolbarPreference.swift").read_text()
        self.assertIn('hiddenKey = "keyboard.toolbar.hidden"', preference)
        self.assertIn("keys: [String] { [phrasesKey, schemeKey, hiddenKey] }", preference)


if __name__ == "__main__":
    unittest.main()

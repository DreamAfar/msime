import SwiftUI

/// 键盘预览在按键上方画什么。
enum KeyboardPreviewTopStrip: Equatable {
  /// 输入中的候选行，和键盘打字时显示的一样。
  case candidates
  /// 空闲时的工具栏：品牌圆片，依次是这些项目，最后是收起箭头。
  case toolbar([KeyboardPreviewToolbarItem])
  /// 完全不画顶栏，用于不需要保留键盘高度的预览。
  case hidden
  /// 不画工具栏内容，但保留 iOS 键盘稳定高度所需的顶栏空间。
  case reserved
}

/// 仅用于展示的键盘，不创建引擎会话，也不访问输入文档。字母层底行（26 键、14/18 键、9 键含右侧大回车）和顶部数字行按用户的「按键布局」画（`keyLayout`、`KeyboardPreviewLetterLayer`），与键盘对得上。默认不画高亮；「按键布局」页传入 `highlightedSlots` 时，把与「标准」不同的键描一圈强调色。
struct KeyboardSkinPreview: View {
  let skin: KeyboardTheme
  let nineKey: Bool
  /// 14 键或 18 键的字母网格；nil 画 26 键字母或九键。
  var letterGrid: LetterKeyGrid?
  var layout: KeyboardGeometry = KeyboardLayoutPreference.geometry
  var heightAdjustment: Double = 0
  var topStrip: KeyboardPreviewTopStrip = .candidates
  /// 「候选栏大小」的倍数：顶栏随它变矮或变高，按键不变；工具栏图标只随它缩小，与键盘的 `KeyboardToolbarButton.contentScale` 一致（#10137）。
  var stripScale: CGFloat = 1
  /// 候选词行的字号点数；候选栏分段传当前设置，让预览跟着字号滑块变。nil 时沿用固定的文字样式，其他调用点的画法不变。
  var candidateFontSize: Int? = nil
  /// 在 q–p 键的上角画数字提示，和设计稿的键盘缩略图一样。
  var letterHints: Bool = false
  /// 字母层底行和顶部数字行按的「按键布局」（底行样式、「符」与「123」互换、顶部数字行）。默认读 App Group 镜像，即这台设备上用户自己的选择：皮肤、工具栏和 AI 皮肤各页想让人看到皮肤装到自己键盘上的样子，所以都按它画；键盘页按正在用的方案校正后传进来。中/英键跟 `layout.showsBottomLanguage`。
  var keyLayout: TouchKeyLayoutStyle = TouchKeyLayoutStyle.mirrored
  /// 九键双拼字母层空格后面的 0。
  var nineKeyZero: Bool = false
  /// 九宫格画哪一种键面：全拼九键的字母、九键双拼的数字加声母韵母、笔画的六个笔画字形。
  /// 键盘页按当前方案传，其余预览页不传，仍是原来的字母九宫格。
  var nineKeyFaces: KeyboardNineKeyFaces = .letters
  /// 「按键布局」页的反馈：与「标准」不同的底行键在键外侧描一圈强调色，键位取自 `TouchKeyLayoutKind.highlightedSlots`。
  /// 默认为空，皮肤、工具栏、候选栏等只做展示的预览不描；被挤动的键宽度没变，不描。
  var highlightedSlots: Set<TouchBottomRowLayout.Slot> = []
  /// 9 键左侧符号栏用了自定义符号表（与出厂不同）时，整栏每一格描强调色，取自 `TouchKeyLayoutKind.highlightsSidebar`。
  var highlightsSidebar: Bool = false
  /// 字母键右上角的角标符号（「显示字母键角标」）。四个分段都按这个开关画；皮肤缩略图不传，仍只画显式传入的数字角标。
  /// 26 键取 `LetterHintSymbols`，14/18 键取每键自己的 `cornerHint` 表（两者符号不同，不能互相顶替）。
  var letterCornerHints: Bool = false
  /// 每个字母键底部那一行的提示（双拼键位提示优先，其次下滑动作短名）。为 nil 时不画，其余预览页的画法不变。
  var bottomHints: [String: String]? = nil
  /// 候选行左侧编码串的字号点数（「编码字号」）；nil 时沿用固定的文字样式。
  var preeditFontSize: Int? = nil
  /// 候选行左侧的编码串本身：候选栏页按「双拼显示原始按键」「按音节分隔」算好传进来（`nimf` / `ni'mf`），
  /// 其余页面和缩略图不传，仍是原来的 `ni hao`。
  var preeditText: String = "ni hao"
  /// 候选行里额外演示的项：云候选和候选混输的符号、emoji、颜文字，由候选栏页的开关决定；
  /// 不传时只画两枚中文候选，其余预览页的画法不变。
  var candidateExtras: [KeyboardCandidateExtra] = []
  /// 空格键上画不画麦克风（「长按空格语音输入」）。关掉后只剩方案短名，与键盘的 `spaceKeyFace` 一致。
  var showsSpaceVoice: Bool = true
  /// 点字母键的回调（参数是小写字母）；为 nil 时字母键不可点。仅 26 键字母层生效。
  var onLetterTap: ((String) -> Void)? = nil
  /// 点 14/18 键的回调（参数是那一格的字母组，如 `qw`）；为 nil 时不可点。仅字母网格生效。
  var onLetterGridTap: ((FourteenKeyLayout.Key) -> Void)? = nil
  /// 正在编辑上下滑动或长按的那个键。26 键传小写字母，14/18 键传 `gestureKey`（`fourteen:qw`）：
  /// 键盘设置页点开这一键的 Sheet 后，预览在它外面描一圈强调色，让人知道下面那张表说的是哪个键；
  /// nil 时不描，其余页面和缩略图的画法不变。
  var highlightedLetter: String? = nil
  /// 点底行键的回调（空格、中/英、符、表情、回车、逗号、句号）；为 nil 时底行不可点。
  /// 键盘页用它让「点预览图里的空格」直接打开空格的上滑/下滑设置，与点字母键同一套。
  var onBottomKeyTap: ((TouchBottomRowLayout.Slot) -> Void)? = nil
  /// 正在编辑上下滑动或长按的那个底行键。键盘设置页点开这一格的 Sheet 后，预览在它外面描一圈强调色；
  /// nil 时不描。与 `highlightedSlots`（「与标准不同」的反馈）是两回事，两种描边不会同时出现。
  var editingSlot: TouchBottomRowLayout.Slot? = nil
  /// 候选行变体也照完整键盘画：底部的家指示条和「方案名 + 回车图标」的底行都画，顶栏高度和工具栏变体一样。
  /// 键盘页四个分段要画同一张键盘，只换顶栏，所以传 true；皮肤编辑器和 AI 皮肤按设计稿的缩略图画，保持 false。
  var fullDeviceBottom: Bool = false
  @Environment(\.colorScheme) private var colorScheme

  private func color(_ value: UIColor) -> Color {
    Color(uiColor: resolved(value))
  }

  private func resolved(_ value: UIColor) -> UIColor {
    value.resolvedColor(with: UITraitCollection(userInterfaceStyle: colorScheme == .dark ? .dark : .light))
  }

  var body: some View {
    KeyboardPreviewCanvas(referenceHeight: canvasHeight, fillsWidth: fullDeviceBottom) { keyboard }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel("\(skin.title)，\(layoutTitle)完整键盘预览")
      .accessibilityIdentifier("fullKeyboardSkinPreview")
  }

  /// 390 点宽时的画布高度。带工具栏和无顶栏两种变体是设计稿的键盘缩略图（390 × 292，去掉工具栏为 234），按键下方以主屏指示条区域收尾；
  /// 候选行变体在皮肤缩略图里保持原先的 260（不带指示条区域），在键盘页（`fullDeviceBottom`）里和工具栏变体一样是 292。
  private var referenceHeight: CGFloat {
    switch topStrip {
    case .hidden: 234
    // 键盘页（`fullDeviceBottom`）里候选行和工具栏行一样高、一样带指示条，画布是 292；
    // 皮肤编辑器和 AI 皮肤仍按设计稿的候选行缩略图 260 画，不带指示条那一段，比例不变。
    case .candidates: (fullDeviceBottom ? 292 : 260) - stripHeight * (1 - stripScale)
    case .toolbar, .reserved: 292 - stripHeight * (1 - stripScale)
    }
  }

  /// 画布高度：设计稿高度加上用户拖出的高度调整；画顶部数字行时再加一排字母行和一道行距，字母键的大小因此不变，就像键盘打开数字行时整块变高一排。
  private var canvasHeight: CGFloat {
    let height: CGFloat = referenceHeight + heightAdjustment
    guard letterLayer.numberRow else { return height }
    let spacing = CGFloat(layout.rowSpacing)
    let strip: CGFloat = stripHeight == 0 ? 0 : stripHeight * stripScale + spacing
    let padding = 7 + (drawsHomeIndicator ? Self.homeIndicatorHeight : 7)
    // 底行以上三排字母行和它们之间两道行距的高度。
    let letters = height - padding - strip - spacing - Self.bottomRowHeight
    return height + max((letters - 2 * spacing) / 3, 0) + spacing
  }

  /// 设计稿缩略图里两种顶栏的高度；缩放顶栏时画布高度同步增减这一段，按键大小因此不变。
  private static let candidateStripHeight: CGFloat = 32
  private static let toolbarStripHeight: CGFloat = 46
  private static let homeIndicatorHeight: CGFloat = 24
  private static let bottomRowHeight: CGFloat = 44
  /// 按键区宽度：画布按 390 点宽画，左右各留 7 点。
  private static let keysWidth: CGFloat = 390 - 14
  /// 14 键第三排两端的功能键宽度，与真实手机键盘保持一致。
  private static let letterGridEdgeWidth: CGFloat = 44

  /// 这一变体顶栏的高度。键盘页四个分段要画同一张键盘，候选行和工具栏行取一样高，切分段时按键不会跟着动；
  /// 皮肤缩略图仍按设计稿的 32。
  private var stripHeight: CGFloat {
    switch topStrip {
    case .hidden: 0
    case .toolbar, .reserved: Self.toolbarStripHeight
    case .candidates: fullDeviceBottom ? Self.toolbarStripHeight : Self.candidateStripHeight
    }
  }

  /// 26 键字母键宽度：第 1 排 10 个字母键在按键区里均分，三排字母键都取这个宽度，与真实键盘一致（第 3 排多出的宽度变成 ⇧/Z、M/⌫ 之间的空隙，而不是把字母键加宽）。键距跟随 `layout.keySpacing`。
  private var letterKeyWidth: CGFloat { (Self.keysWidth - CGFloat(layout.keySpacing) * 9) / 10 }

  /// 工具栏图标和标志只随顶栏缩小、不随它放大。
  private var toolbarContentScale: CGFloat { min(1, stripScale) }

  /// 键盘页的四个分段画同一张键盘：候选行变体也画主屏指示条，底行和另外三段一样是「方案名 + 回车图标」。
  private var drawsHomeIndicator: Bool { fullDeviceBottom || topStrip != .candidates }

  private var layoutTitle: String { nineKey ? "9 键" : letterGrid?.title ?? "26 键" }

  // Match the native nine-key sidebar proportions within the 390-point canvas.
  private var nineKeySidebarWidth: CGFloat { (390 - 14) * layout.sidebarRatio }

  private var keyboard: some View {
    VStack(spacing: 0) {
      VStack(spacing: layout.rowSpacing) {
        if topStrip != .hidden { strip }
        keys
      }
      .padding(.horizontal, 7).padding(.top, 7).padding(.bottom, drawsHomeIndicator ? 0 : 7)
      if drawsHomeIndicator { homeIndicator }
    }
    .foregroundStyle(color(skin.keyForeground))
    .background(KeyboardSkinBackdrop(skin: skin))
    .clipShape(RoundedRectangle(cornerRadius: 12))
  }

  @ViewBuilder
  private var strip: some View {
    switch topStrip {
    case .candidates: candidateStrip
    case .toolbar(let items): toolbarStrip(items)
    case .hidden: EmptyView()
    case .reserved: Color.clear.frame(height: Self.toolbarStripHeight * stripScale)
    }
  }

  private var candidateStrip: some View {
    HStack(spacing: 10) {
      Text(preeditText).font(preeditFont)
        .foregroundStyle(color(skin.accent))
      Text("你好").font(candidateWordFont(weight: .medium))
      Text("你号").font(candidateWordFont(weight: .regular))
      ForEach(candidateExtras) { extra in candidateExtra(extra) }
      Spacer(minLength: 0)
      Text(nineKey ? "九键" : letterGrid?.title ?? "全拼").font(candidateHintFont)
    }
    .lineLimit(1)
    .minimumScaleFactor(0.6)
    .padding(.horizontal, 6).frame(height: stripHeight * stripScale)
    .background(color(skin.keyBackground).opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
  }

  /// 候选行里多画的一项。云候选画一枚云图标加「云候选」，与键盘给云端来源的候选挂的云标记同一个意思；
  /// 混输的示例直接写它加进来的是什么——符号、一个 emoji、一个颜文字，让人一眼看出开关的作用。
  @ViewBuilder
  private func candidateExtra(_ extra: KeyboardCandidateExtra) -> some View {
    switch extra {
    case .cloud:
      HStack(spacing: 3) {
        Image(systemName: "cloud.fill").foregroundStyle(color(skin.secondary))
        Text("云候选")
      }
      .font(candidateHintFont)
    case .symbol:
      Text("±").font(candidateHintFont)
    case .emoji:
      Text("😀").font(candidateHintFont)
    case .kaomoji:
      Text("(๑•̀ㅂ•́)و").font(candidateHintFont)
    }
  }

  /// 候选词按「候选字号」与「候选栏大小」一起缩放，与键盘用同一条 `CandidateFontPreference.font`；
  /// 没传字号时回到原来的 `.subheadline`，其他预览页的画法不变。
  private func candidateWordFont(weight: Font.Weight) -> Font {
    guard let size = candidateFontSize else { return Font.subheadline.weight(weight) }
    let scale = CGFloat(size) / CGFloat(CandidateFontPreference.defaultCandidateSize) * stripScale
    return Font(CandidateFontPreference.font(.subheadline, scale: scale)).weight(weight)
  }

  private var candidateHintFont: Font {
    guard candidateFontSize != nil else { return .caption }
    return candidateWordFont(weight: .regular)
  }

  /// 候选行左侧的编码串按「编码字号」缩放，与候选词的「候选字号」分开；没传时沿用候选字号的画法。
  /// 文本样式用 `UIFont.TextStyle` 的 `.caption1`（UIKit 里没有 `.caption`，那是 SwiftUI 的叫法），
  /// 与键盘候选栏画编码串的那处一致。
  private var preeditFont: Font {
    guard let size = preeditFontSize else { return candidateHintFont }
    let scale = CGFloat(size) / CGFloat(CandidateFontPreference.defaultPreeditSize) * stripScale
    return Font(CandidateFontPreference.font(.caption1, scale: scale))
  }

  /// 用皮肤配色画的空闲工具栏：品牌圆片，各项目等宽排列，最后是收起箭头。
  private func toolbarStrip(_ items: [KeyboardPreviewToolbarItem]) -> some View {
    HStack(spacing: 0) {
      brandMark.frame(maxWidth: .infinity)
      ForEach(Array(items.enumerated()), id: \.offset) { _, item in
        Group {
          if let symbol = item.symbol {
            Image(systemName: symbol).font(.system(size: 17 * toolbarContentScale))
          } else {
            Text(item.character).font(.system(size: 16 * toolbarContentScale, weight: .medium))
          }
        }
        .frame(maxWidth: .infinity)
      }
      Image(systemName: "chevron.down").font(.system(size: 15 * toolbarContentScale, weight: .semibold))
        .frame(maxWidth: .infinity)
    }
    .lineLimit(1)
    .frame(height: Self.toolbarStripHeight * stripScale)
  }

  /// 键盘品牌键：固定配色的水杉标志本身就是外框，不再垫圆片；占位仍是原来 22 点的圆片，标志按原来的 13 点画。
  private var brandMark: some View {
    MSIMELogoMark()
      .frame(width: 13 * toolbarContentScale, height: 13 * toolbarContentScale)
      .frame(width: 22 * toolbarContentScale, height: 22 * toolbarContentScale)
  }

  /// 按键下方系统画主屏指示条的区域，指示条用按键色。
  private var homeIndicator: some View {
    Capsule().fill(color(skin.keyForeground).opacity(0.85))
      .frame(width: 134, height: 5)
      .frame(maxWidth: .infinity).frame(height: Self.homeIndicatorHeight)
  }

  /// 字母层的框架、顶部数字行和底行，按用户在「按键布局」里选的样式（`keyLayout`）和中/英键、逗号句号、符号键盘设置排，与键盘取自同一张表（`KeyboardPreviewLetterLayer`）。
  private var letterLayer: KeyboardPreviewLetterLayer {
    KeyboardPreviewLetterLayer(nineKey: nineKey, letterGrid: letterGrid != nil, style: keyLayout,
                               language: layout.showsBottomLanguage, nineKeyZero: nineKeyZero,
                               hidePunctuation: layout.hidesPunctuation, hideSymbol: layout.hidesSymbol)
  }

  /// 带工具栏或不带顶栏的 26 键与 14/18 键缩略图照设计稿画底行键面：空格上是麦克风和方案名，回车是图标；候选行变体和九键写「空格」「换行」。
  private var miniatureBottomRow: Bool { drawsHomeIndicator && !nineKey }

  @ViewBuilder
  private var keys: some View {
    let layer = letterLayer
    if layer.tallReturn {
      nineKeyTallReturn(layer)
    } else {
      letterBlock(layer)
      bottomRow(layer.bottomRow, width: Self.keysWidth)
    }
  }

  /// 底行以上的按键：九键是符号栏、九宫格和右列，其余是（顶部数字行和）字母行。
  @ViewBuilder
  private func letterBlock(_ layer: KeyboardPreviewLetterLayer) -> some View {
    if nineKey {
      HStack(spacing: 6) {
        nineKeySidebar(layer.nineKeySidebar)
        nineKeyGrid
        nineKeyControls(layer.nineKeyControls)
      }.frame(maxHeight: .infinity)
    } else if letterGrid == .eighteenKey {
      GeometryReader { proxy in
        VStack(spacing: layout.rowSpacing) {
          if layer.numberRow { numberRow }
          ForEach(Array(EighteenKeyLayout.rows.enumerated()), id: \.offset) { index, keys in
            letterGridPreviewRow(keys, index: index, width: proxy.size.width, eighteen: true)
          }
        }
      }.frame(maxHeight: .infinity)
    } else if letterGrid == .fourteenKey {
      VStack(spacing: layout.rowSpacing) {
        if layer.numberRow { numberRow }
        ForEach(Array(FourteenKeyLayout.rows.enumerated()), id: \.offset) { index, keys in
          letterGridPreviewRow(keys, index: index, width: nil, eighteen: false)
        }
      }.frame(maxHeight: .infinity)
    } else {
      VStack(spacing: layout.rowSpacing) {
        if layer.numberRow { numberRow }
        // 第一行在皮肤页（letterHints）画数字角标 1–0；按键布局页（onLetterTap）画真实角标符号。
        letterRow(Array("qwertyuiop").map(String.init),
                  hints: letterHints ? Array("1234567890").map(String.init) : nil)
        letterRow(Array("asdfghjkl").map(String.init)).padding(.horizontal, 376 * layout.letterInsetRatio)
        HStack(spacing: CGFloat(layout.keySpacing)) {
          key("⇧", function: true).frame(width: Self.letterGridEdgeWidth)
          Spacer(minLength: 0)
          letterRow(Array("zxcvbnm").map(String.init), keyWidth: letterKeyWidth)
          Spacer(minLength: 0)
          key("⌫", function: true).frame(width: Self.letterGridEdgeWidth)
        }.frame(maxWidth: .infinity)
      }.frame(maxHeight: .infinity)
    }
  }

  /// 14/18 键预览按共享的等宽/宽窄偏好分配三排字母键；空白格只用于展示，真实键盘由 `KeyGapRouting` 转发触摸。
  @ViewBuilder
  private func letterGridPreviewRow(_ keys: [FourteenKeyLayout.Key], index: Int, width: CGFloat?, eighteen: Bool) -> some View {
    let varied = keyLayout.letterWidths == .varied
    let first = (eighteen ? EighteenKeyLayout.rows : FourteenKeyLayout.rows)[0]
    let firstTotal = first.reduce(CGFloat.zero) { $0 + keyLayout.letterWidths.weight(for: $1.letters) }
    let currentTotal = keys.reduce(CGFloat.zero) { $0 + keyLayout.letterWidths.weight(for: $1.letters) }
    let rest = varied ? max(0, (firstTotal - currentTotal) / 2) : 0
    let totalWidth = width ?? Self.keysWidth
    let unit = (totalWidth - 5 * CGFloat(first.count - 1)) / firstTotal
    let gapCorrection = varied ? -CGFloat(max(0, first.count - keys.count)) * 5 / 2 : 0
    let spacerWidth = max(0, rest * unit + gapCorrection)
    let equalEdgeWidth = Self.letterGridEdgeWidth
    let edgeWidth = varied ? spacerWidth : equalEdgeWidth
    let cells = (index == 2 ? ["符"] : []) + keys.map(\.face) + (index == 2 ? ["⌫"] : [])
    let fixedEdges = index == 2 && !eighteen ? 2 * equalEdgeWidth : 0
    let equalUnit = (totalWidth - 5 * CGFloat(cells.count - 1) - fixedEdges)
      / CGFloat(eighteen && index == 2 ? cells.count : keys.count)
    HStack(spacing: 5) {
      if index < 2 && varied && rest > 0 { Color.clear.frame(width: spacerWidth) }
      ForEach(Array(cells.enumerated()), id: \.offset) { cellIndex, face in
        let isEdge = index == 2 && (cellIndex == 0 || cellIndex == cells.count - 1)
        let letterIndex = min(max(cellIndex - (index == 2 ? 1 : 0), 0), keys.count - 1)
        let letterWidth = varied ? unit * keyLayout.letterWidths.weight(for: keys[letterIndex].letters) : equalUnit
        let fixedWidth: CGFloat? = isEdge ? (varied ? edgeWidth : (eighteen ? equalUnit : equalEdgeWidth)) : letterWidth
        // 14/18 键的角标和 26 键一样按「显示字母键角标」画，符号取这一键自己的 `cornerHint` 表（14 键与 18 键各一张）；分词键和 ⌫ 不画。
        let cornerHint = !isEdge && letterCornerHints ? keys[letterIndex].cornerHint : nil
        let cell = key(face, function: isEdge, hint: cornerHint, letterSpacing: !isEdge && face.count > 1 ? 2.4 : 0)
          .frame(width: fixedWidth)
          .frame(maxHeight: .infinity)
          .overlay { editingRing(!isEdge && keys[letterIndex].gestureKey == highlightedLetter) }
        if !isEdge, let onLetterGridTap {
          cell.contentShape(Rectangle()).onTapGesture { onLetterGridTap(keys[letterIndex]) }
        } else {
          cell
        }
      }
      if index < 2 && varied && rest > 0 { Color.clear.frame(width: spacerWidth) }
    }
    .frame(width: totalWidth)
  }

  /// 「按键布局」的顶部数字行：一排等宽的 1 到 0，与热力图同一张表。
  private var numberRow: some View {
    row(TypingKeyHeatmap.numberRow.map(\.face))
  }

  /// 九键左侧的标点栏，标点自上而下各占一格。用了自定义符号表时每一格在栏内描一圈强调色（`highlightsSidebar`）。
  private func nineKeySidebar(_ marks: [String]) -> some View {
    VStack(spacing: 5) {
      ForEach(Array(marks.enumerated()), id: \.offset) { _, mark in
        key(mark)
          .overlay {
            if highlightsSidebar {
              RoundedRectangle(cornerRadius: skin.cornerRadius, style: .continuous)
                .inset(by: 2)
                .strokeBorder(MetasequoiaTheme.accent, lineWidth: 2)
                .allowsHitTesting(false)
            }
          }
      }
    }.frame(width: nineKeySidebarWidth)
  }

  /// 九宫格，与键盘同一块位置：全拼九键印字母（1 键是符号入口），九键双拼印数字加这一键的声母、韵母，
  /// 笔画换成两排六个笔画字形。三者共用外框、左侧符号栏和右列，只有中间这九格不一样。
  @ViewBuilder
  private var nineKeyGrid: some View {
    switch nineKeyFaces {
    case .strokes:
      // 笔画的六个键：横 竖 撇 / 点 折 通配，字形下面一行小字是笔画名，与键盘的 `StrokeKeypadView` 相同。
      VStack(spacing: layout.rowSpacing) {
        ForEach(Array(StrokeKeyLayout.rows.enumerated()), id: \.offset) { _, keys in
          HStack(spacing: CGFloat(layout.keySpacing)) {
            ForEach(keys, id: \.ascii) { stroke in strokeKey(stroke.face, name: stroke.name) }
          }
        }
      }
    case .digits(let hints):
      // 九键双拼：数字是主标签，下面一行是这个键上的声母、韵母；表没取到时只印数字。
      VStack(spacing: layout.rowSpacing) {
        ForEach(Self.nineKeyDigitRows, id: \.self) { digits in
          HStack(spacing: CGFloat(layout.keySpacing)) {
            ForEach(digits, id: \.self) { digit in nineKeyDigit(digit, hint: hints[digit]) }
          }
        }
      }
    case .letters:
      VStack(spacing: layout.rowSpacing) {
        row(["@#", "ABC", "DEF"])
        row(["GHI", "JKL", "MNO"])
        row(["PQRS", "TUV", "WXYZ"])
      }
    }
  }

  /// 九宫格的数字，按键盘的三行排：1–9 各占一格。
  private static let nineKeyDigitRows = [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"]]

  /// 九键双拼的一个数字键：数字作主标签，下面一行是这一键上的声母、韵母（键盘上是 `subtitle`）。
  private func nineKeyDigit(_ digit: String, hint: String?) -> some View {
    ZStack {
      keySurface()
      VStack(spacing: 0) {
        Text(digit).font(.system(size: 15, weight: .medium))
          .foregroundStyle(color(skin.keyForeground))
        if let hint, !hint.isEmpty {
          Text(hint).font(.system(size: 8)).foregroundStyle(color(skin.secondary))
            .lineLimit(1).minimumScaleFactor(0.6)
        }
      }.padding(.horizontal, 1)
    }
  }

  /// 笔画的一个键：键面是笔画字形，下面一行小字是笔画名（横、竖、撇…），与键盘一样用强调色。
  private func strokeKey(_ face: String, name: String) -> some View {
    ZStack {
      keySurface()
      VStack(spacing: 0) {
        Text(face).font(.system(size: 17, weight: .medium)).foregroundStyle(color(skin.keyForeground))
        Text(name).font(.system(size: 8)).foregroundStyle(color(skin.accent))
          .lineLimit(1).minimumScaleFactor(0.6)
      }
    }
  }

  /// 九键右列在九宫格旁的几格，都画成功能键。笔画没有音节可分，中间那一格在键盘上是「重输」而不是「分词」。
  private func nineKeyControls(_ titles: [String]) -> some View {
    VStack(spacing: layout.rowSpacing) {
      ForEach(Array(titles.enumerated()), id: \.offset) { index, title in
        key(nineKeyControlFace(title, index: index, count: titles.count), function: true)
      }
    }.frame(width: nineKeySidebarWidth)
  }

  /// 右列中间那一格的字：拼音九键和九键双拼组字时是「分词」，笔画没有音节可分，键盘把它换成「重输」
  /// （`NineKeyMiddleKey.resolve(stroke:)`）。右列只有 ⌫ 和这一格时它也还是中间那一格。
  private func nineKeyControlFace(_ title: String, index: Int, count: Int) -> String {
    guard case .strokes = nineKeyFaces, index == count / 2 else { return title }
    return "重输"
  }

  /// 九键「右侧大回车」：符号栏下方是 符，九宫格下方是底行中间几格，右列 ⌫ 和分词下面的回车从第三行一直伸到底行，与键盘和「按键布局」页的画法相同。整块占九宫格加底行的高度，回车的高度是一排九宫格、一道行距和底行之和。
  private func nineKeyTallReturn(_ layer: KeyboardPreviewLetterLayer) -> some View {
    let side = nineKeySidebarWidth
    let gridWidth = Self.keysWidth - side * 2 - 6 * 2
    let spacing = CGFloat(layout.rowSpacing)
    return GeometryReader { proxy in
      let rowHeight = max((proxy.size.height - Self.bottomRowHeight - spacing * 3) / 3, 0)
      HStack(alignment: .top, spacing: 6) {
        VStack(spacing: spacing) {
          nineKeySidebar(layer.nineKeySidebar)
          if let symbols = layer.bottomRow.first {
            bottomKey(symbols.slot).frame(height: Self.bottomRowHeight)
              .overlay { slotHighlight(symbols.slot) }
              .overlay { editingRing(symbols.slot == editingSlot) }
          }
        }.frame(width: side)
        VStack(spacing: spacing) {
          nineKeyGrid
          bottomRow(Array(layer.bottomRow.dropFirst().dropLast()), width: gridWidth)
        }.frame(width: gridWidth)
        VStack(spacing: spacing) {
          ForEach(Array(layer.nineKeyControls.enumerated()), id: \.offset) { _, title in
            key(title, function: true).frame(height: rowHeight)
          }
          if let enter = layer.bottomRow.last {
            bottomKey(enter.slot).frame(height: rowHeight + spacing + Self.bottomRowHeight)
              .overlay { slotHighlight(enter.slot) }
              .overlay { editingRing(enter.slot == editingSlot) }
          }
        }.frame(width: side)
      }
    }.frame(maxHeight: .infinity)
  }

  /// 一排按份额分宽的底行键：`width` 扣掉键距后按 `TouchBottomRowLayout` 的份额分给各键。
  private func bottomRow(_ keys: [TouchBottomRowLayout.Key], width: CGFloat) -> some View {
    let spacing: CGFloat = miniatureBottomRow ? 5 : 6
    let total = keys.reduce(0) { $0 + $1.weight }
    let unit = total > 0 ? max(width - spacing * CGFloat(max(keys.count - 1, 0)), 0) / total : 0
    return HStack(spacing: spacing) {
      ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
        // 键盘页让底行也可点（`onBottomKeyTap`）：点空格就打开空格的上滑/下滑设置。其余页面不装手势，保持纯展示。
        Group {
          if let onBottomKeyTap {
            bottomKey(key.slot)
              .contentShape(Rectangle())
              .onTapGesture { onBottomKeyTap(key.slot) }
          } else {
            bottomKey(key.slot)
          }
        }
        .frame(width: unit * key.weight)
        .overlay { slotHighlight(key.slot) }
        .overlay { editingRing(key.slot == editingSlot) }
      }
    }
    .frame(height: Self.bottomRowHeight)
  }

  /// 底行一格的键面，与键盘一致：符、123、表情键和 中 是功能键，回车用操作色。
  @ViewBuilder
  private func bottomKey(_ slot: TouchBottomRowLayout.Slot) -> some View {
    switch slot {
    case .symbols: key("符", function: true)
    case .layer: key("123", function: true)
    case .globe: symbolKey("globe", function: true)
    case .emoji: symbolKey("face.smiling", function: true)
    case .comma: key("，")
    case .period: key("。")
    case .zero: key("0")
    case .language: key("中", function: true)
    case .space:
      if miniatureBottomRow {
        ZStack {
          keySurface()
          HStack(spacing: 3) {
            // 关掉「长按空格语音输入」后不画麦克风，只剩方案短名，与键盘的 `spaceKeyFace` 一致。
            if showsSpaceVoice { Image(systemName: "mic.fill").font(.system(size: 11)) }
            Text(letterGrid?.title ?? "全拼").font(.system(size: 11))
          }
          .foregroundStyle(color(skin.secondary))
        }
      } else {
        key("空格")
      }
    case .returnKey:
      if miniatureBottomRow { symbolKey("return", emphasized: true) } else { key("换行", emphasized: true) }
    }
  }

  /// 「按键布局」页的反馈：与「标准」不同的键在键外侧隔一点描一圈强调色，与原来的整块示意图同一画法。
  /// 回车本身是强调色实底，贴着键描会看不出来，所以往外让 3.5 点。
  @ViewBuilder
  private func slotHighlight(_ slot: TouchBottomRowLayout.Slot) -> some View {
    if highlightedSlots.contains(slot) {
      RoundedRectangle(cornerRadius: skin.cornerRadius, style: .continuous)
        .inset(by: -3.5)
        .strokeBorder(MetasequoiaTheme.accent, lineWidth: 2)
        .allowsHitTesting(false)
    }
  }

  /// 画图标的按键，底色规则同 `key`。
  private func symbolKey(_ name: String, emphasized: Bool = false, function: Bool = false) -> some View {
    ZStack {
      keySurface(emphasized: emphasized, function: function)
      Image(systemName: name).font(.system(size: 15, weight: .medium))
        .foregroundStyle(color(emphasized ? skin.actionForeground : skin.keyForeground))
    }
  }

  /// 一行等宽按键；`hints` 每个键各有一个时，把角标提示和对应标题配对。
  private func row(_ titles: [String], hints: [String] = []) -> some View {
    HStack(spacing: CGFloat(layout.keySpacing)) {
      ForEach(Array(titles.enumerated()), id: \.offset) { index, title in
        key(title, hint: index < hints.count ? hints[index] : nil)
      }
    }
  }

  /// 26 键字母行：按键布局页（`onLetterTap` 非 nil）时每个键右上角画真实角标符号（`LetterHintSymbols`）并标动作徽标、
  /// 可点；否则保持纯展示——皮肤页只给第一行画 `hints` 里的数字角标，其余行不画。键面字母显示大写，与真实键盘一致。
  /// `keyWidth` 给定时每个字母键固定成这个宽度（第 3 排 7 键与第 1 排 10 键等宽），不给定时整行均分。
  private func letterRow(_ titles: [String], hints: [String]? = nil, keyWidth: CGFloat? = nil) -> some View {
    HStack(spacing: CGFloat(layout.keySpacing)) {
      ForEach(Array(titles.enumerated()), id: \.offset) { index, title in
        let lower = title.lowercased()
        // 右上角：四个分段都按「显示字母键角标」画真实符号；皮肤页不传这个开关，仍只画显式传入的数字角标。
        let hint = letterCornerHints
          ? LetterHintSymbols.hint(for: lower)
          : (hints.flatMap { index < $0.count ? $0[index] : nil })
        letterKey(title.uppercased(), hint: hint, bottomHint: bottomHints?[lower], letter: lower,
                  highlighted: lower == highlightedLetter)
          .frame(width: keyWidth)
      }
    }
  }

  /// 一个可选的字母键：角标画在右上角，底部一行提示（双拼键位或下滑动作）叠在键下方，点按回调。
  /// 提示和点击都只在提供时才生效；四页共用同一份提示，切分段不会一种键盘两种键面。
  /// `highlighted` 为真时（这个键的上下滑动/长按设置正开着）在键外描一圈强调色。
  @ViewBuilder
  private func letterKey(_ title: String, hint: String?, bottomHint: String?, letter: String,
                         highlighted: Bool = false) -> some View {
    let face = key(title, hint: hint)
      .overlay(alignment: .bottom) {
        if let bottomHint {
          Text(bottomHint).font(.system(size: 8)).foregroundStyle(color(skin.secondary))
            .lineLimit(1).minimumScaleFactor(0.5).padding(.horizontal, 1).padding(.bottom, 1)
        }
      }
      .overlay { editingRing(highlighted) }
    if let onLetterTap {
      face.contentShape(Rectangle()).onTapGesture { onLetterTap(letter) }
    } else {
      face
    }
  }

  /// 正在编辑的键（字母键或底行键）：往外让 2 点描一圈强调色，与底行「与标准不同」的描边同一画法，
  /// 但让得少一些——字母键之间只有 3–6 点的键距，外扩太多会压到相邻键上。
  @ViewBuilder
  private func editingRing(_ active: Bool) -> some View {
    if active {
      RoundedRectangle(cornerRadius: skin.cornerRadius, style: .continuous)
        .inset(by: -2)
        .strokeBorder(MetasequoiaTheme.accent, lineWidth: 2)
        .allowsHitTesting(false)
    }
  }

  /// 一个按键。`function` 标记 shift、删除、123、中等功能键，键盘用 `functionKeyBackground`（设计稿的 `kb.spec`）填充它们，而不是字母键颜色；`emphasized` 是用操作色的回车键。
  private func key(_ title: String, emphasized: Bool = false, function: Bool = false, hint: String? = nil,
                   letterSpacing: CGFloat = 0) -> some View {
    Text(title).font(.system(size: nineKey ? 13 : 15, weight: .medium, design: skin.usesMonospacedFont ? .monospaced : .default))
      .kerning(letterSpacing)
      .lineLimit(1).minimumScaleFactor(0.7)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .foregroundStyle(color(emphasized ? skin.actionForeground : skin.keyForeground))
      .background(keySurface(emphasized: emphasized, function: function))
      .overlay(alignment: .topTrailing) {
        if let hint {
          Text(hint).font(.system(size: 9)).foregroundStyle(color(skin.secondary))
            .padding(.top, 2).padding(.trailing, 3)
        }
      }
  }
  @ViewBuilder
  private func keySurface(emphasized: Bool = false, function: Bool = false) -> some View {
    if let design = skin.design {
      // 键盘设计里的功能键和字母键画法相同，正如 `functionKeyBackground` 所规定。
      SkinKeySurface(design: design, action: emphasized)
    } else {
    RoundedRectangle(cornerRadius: skin.cornerRadius)
      .fill(color(emphasized ? skin.actionBackground : function ? skin.functionKeyBackground : skin.keyBackground))
      .overlay(RoundedRectangle(cornerRadius: skin.cornerRadius).stroke(color(skin.borderColor), lineWidth: skin.borderWidth))
      .shadow(color: skin.hasShadow ? color(skin.shadowColor) : .clear, radius: skin.shadowRadius, y: skin.shadowOffset)
    }
  }
}

struct SkinDesignThumbnail: View {
  let skin: KeyboardTheme
  var body: some View {
    HStack(spacing: 4) {
      ForEach(["A", "S", "↵"], id: \.self) { title in
        Text(title).font(.system(size: 15, weight: .medium, design: skin.usesMonospacedFont ? .monospaced : .default))
          .foregroundStyle(Color(uiColor: title == "↵" ? skin.actionForeground : skin.keyForeground))
          .frame(width: 23, height: 32)
          .background {
            if let design = skin.design {
              SkinKeySurface(design: design, action: title == "↵", scale: 0.6)
            } else {
            RoundedRectangle(cornerRadius: skin.cornerRadius * 0.6)
              .fill(Color(uiColor: title == "↵" ? skin.actionBackground : skin.keyBackground))
              .overlay(RoundedRectangle(cornerRadius: skin.cornerRadius * 0.6)
                .stroke(Color(uiColor: skin.borderColor), lineWidth: skin.borderWidth))
              .shadow(color: skin.hasShadow ? Color(uiColor: skin.shadowColor) : .clear, radius: skin.shadowRadius, y: skin.shadowOffset)
            }
          }
      }
    }
    .padding(7).frame(width: 94, height: 56)
    .background(KeyboardSkinBackdrop(skin: skin))
    .clipShape(RoundedRectangle(cornerRadius: 9))
    .accessibilityHidden(true)
  }
}

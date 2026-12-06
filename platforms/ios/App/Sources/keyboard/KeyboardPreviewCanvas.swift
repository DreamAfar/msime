import SwiftUI

// Render a complete keyboard at its reference size, then scale every dimension together.
// Callers can constrain width or available space without flattening rows or clipping keys.
struct KeyboardPreviewCanvas<Content: View>: View {
  private let content: Content
  private let referenceHeight: CGFloat
  /// 按宽度定大小：宽度取父视图给的整宽，高度跟着宽度算，纵向空间不够也不整块缩小。
  /// 键盘页四个分段上方的纵向空间并不一样，交给 `aspectRatio` 会让同一张键盘在四页大小不同、
  /// 左右留出不同的空隙，切分段时看得出来。其余预览仍按可用的宽高比缩放。
  private let fillsWidth: Bool
  init(referenceHeight: CGFloat = 260, fillsWidth: Bool = false, @ViewBuilder content: () -> Content) {
    self.referenceHeight = referenceHeight
    self.fillsWidth = fillsWidth
    self.content = content()
  }

  var body: some View {
    if fillsWidth {
      WidthDrivenRatioLayout(ratio: 390 / referenceHeight) {
        GeometryReader { geometry in
          canvas(size: geometry.size)
        }
      }
    } else {
      GeometryReader { geometry in
        canvas(size: geometry.size)
      }.aspectRatio(390.0 / referenceHeight, contentMode: .fit)
    }
  }

  private func canvas(size: CGSize) -> some View {
    let scale = fillsWidth ? size.width / 390 : min(size.width / 390, size.height / referenceHeight)
    return content.frame(width: 390, height: referenceHeight)
      .scaleEffect(scale, anchor: .topLeading)
      .frame(width: size.width, height: size.height, alignment: .topLeading)
  }
}

/// 宽度决定高度：忽略父视图给的高度，只按它给的宽度算，键盘页四个分段的预览因此一样大。
private struct WidthDrivenRatioLayout: Layout {
  let ratio: CGFloat

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
    let width = proposal.width ?? 390
    return CGSize(width: width, height: width / ratio)
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
    for subview in subviews {
      subview.place(at: bounds.origin, anchor: .topLeading,
                    proposal: ProposedViewSize(width: bounds.width, height: bounds.height))
    }
  }
}

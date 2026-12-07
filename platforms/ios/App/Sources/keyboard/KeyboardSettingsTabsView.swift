import SwiftUI

/// 键盘页：布局样式、键盘设置、候选栏、工具栏四个分段在同一层，共用「键盘」入口。
/// 正文复用已有的四个页面，分段由容器持有；各页把分段画在自己的预览和表单之间，
/// 这样预览仍是同一个页面实例在驱动，切样式、拖高度、点键编辑的即时反馈都不丢。
struct KeyboardSettingsTabsView: View {
  enum Tab: String, Hashable {
    case keyLayout, layout, candidate, toolbar

    var title: String {
      switch self {
      case .keyLayout: return "布局样式"
      case .layout: return "键盘设置"
      case .candidate: return "候选栏"
      case .toolbar: return "工具栏"
      }
    }
  }

  @State private var tab: Tab
  @State private var showsReset = false
  @ObservedObject private var previewState = KeyboardPreviewState.shared

  init(initialTab: Tab = .layout) {
    _tab = State(initialValue: initialTab)
  }

  /// 搜索「按键布局」时直接落在布局样式分段；其余关键词落键盘设置。
  init(searchAnchor: String?) {
    self.init(initialTab: searchAnchor == "按键布局" ? .keyLayout : .layout)
  }

  var body: some View {
    let tabs = AnyView(
      DesignSegmentedControl(items: Self.tabs.map { (title: $0.title, value: $0) }, selection: $tab,
                             style: .rounded, identifierPrefix: "keyboardTab",
                             itemIdentifier: { "keyboardTab_\($0.rawValue)" })
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    )
    Group {
      switch tab {
      case .keyLayout: KeyboardKeyLayoutSettingsView(embedded: true, tabBar: tabs)
      case .layout: KeyboardLayoutSettingsView(embedded: true, tabBar: tabs)
      case .candidate:
        CandidateOptionsSettingsView(embedded: true, tabBar: tabs, preview: AnyView(candidatePreview))
      case .toolbar: KeyboardToolbarSettingsView(embedded: true, tabBar: tabs)
      }
    }
    .navigationTitle("键盘")
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      // 四段共用一套重置：勾哪段重置哪段，二次确认后才动偏好。
      ToolbarItem(placement: .topBarTrailing) {
        Button("重置默认") { showsReset = true }
          .accessibilityIdentifier("keyboardResetDefaults")
      }
    }
    .sheet(isPresented: $showsReset) { KeyboardSettingsResetSheet() }
    .designCanvasBackground()
    .tint(MetasequoiaTheme.accent)
    // 进入和回到前台都重读一次共享预览状态：工具栏开关可能在键盘里改过，四个分段的顶栏要用最新的。
    .reloadOnAppearAndActive { previewState.reload() }
    // 键盘页是二级页：进来就收起底部标签栏，把纵向空间让给预览和表单，返回时系统恢复；
    // 左滑返回仍走导航栈的边缘手势，与 AI 对话页一致。
    .toolbar(.hidden, for: .tabBar)
  }

  /// 候选栏分段的顶栏是候选词行，字号和行高读共享状态，随候选栏页的两个滑块实时变；
  /// 键盘本身和另外三个分段是同一张，只有这一行不同。
  private var candidatePreview: some View {
    KeyboardPreviewPane(
      state: previewState, topStrip: .candidates,
      identifier: "candidateKeyboardPreview")
  }

  private static let tabs: [Tab] = [.keyLayout, .layout, .candidate, .toolbar]
}

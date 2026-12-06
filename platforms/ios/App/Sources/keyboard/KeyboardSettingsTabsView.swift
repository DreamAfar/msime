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
      case .candidate: CandidateOptionsSettingsView(embedded: true, tabBar: tabs)
      case .toolbar: KeyboardToolbarSettingsView(embedded: true, tabBar: tabs)
      }
    }
    .navigationTitle("键盘")
    .navigationBarTitleDisplayMode(.inline)
    .designCanvasBackground()
    .tint(MetasequoiaTheme.accent)
  }

  private static let tabs: [Tab] = [.keyLayout, .layout, .candidate, .toolbar]
}

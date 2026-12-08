import SwiftUI

/// 「键盘设置 → 扇形菜单」：空格弧形上滑弹出的两层四格菜单，每格的动作和格子底色都在这里改。
/// 设置存在 App Group 的本机偏好里，键盘扩展下一次出现时读到；不写共享文档、不随账号同步。
struct SpaceArcFanSettingsView: View {
  @AppStorage(SpaceArcFanPreference.actionsKey, store: SpaceArcFanPreference.defaults)
  private var storedActions = SpaceArcFanPreference.defaultActionIDs.joined(separator: ",")
  @AppStorage(SpaceArcFanPreference.backgroundAlphaKey, store: SpaceArcFanPreference.defaults)
  private var backgroundPercent = SpaceArcFanPreference.defaultBackgroundPercent

  private var actions: [String] {
    get {
      let ids = storedActions.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
      return ids.count == SpaceArcFanPreference.defaultActionIDs.count ? ids : SpaceArcFanPreference.defaultActionIDs
    }
    set { storedActions = newValue.joined(separator: ",") }
  }

  var body: some View {
    ScrollView {
      VStack(spacing: 28) {
        DesignGroup(title: "格子动作") {
          ForEach(0..<SpaceArcFanPreference.defaultActionIDs.count, id: \.self) { index in
            let ring = index < 4 ? "内圈" : "外圈"
            let slot = index % 4 + 1
            DesignSelectRow(title: "\(ring)第 \(slot) 格", options: Self.actionOptions,
                            selection: Binding(get: { actions[index] }, set: { value in
                              var next = actions
                              next[index] = value
                              actions = next
                            }),
                            sheetTitle: "\(ring)第 \(slot) 格", identifier: "spaceArcFanAction\(index)")
            if index == 3 { DesignDivider() }
          }
        }

        DesignGroup(title: "外观", footer: "按住空格沿弧线上滑，松手落在哪一格就执行哪一格。向右滑在右边展开，向左滑在左边展开；菜单弹出时键盘压一层 15% 的黑色。") {
          DesignSliderRow(title: "背景不透明度",
                          info: "扇形格子底色的深浅；选中那一格保持原样",
                          value: Binding(get: { Double(backgroundPercent) },
                                         set: { backgroundPercent = Int($0.rounded()) }),
                          range: Double(SpaceArcFanPreference.backgroundPercentRange.lowerBound)...Double(SpaceArcFanPreference.backgroundPercentRange.upperBound),
                          step: Double(SpaceArcFanPreference.backgroundPercentStep),
                          identifier: "spaceArcFanBackgroundAlpha") { "\(Int($0))%" }
        }
      }
      .padding(.vertical, 20)
    }
    .navigationTitle("扇形菜单")
    .navigationBarTitleDisplayMode(.inline)
  }

  private static let actionOptions: [DesignOption<String>] =
    SpaceArcFanPreference.actionOptions.map { DesignOption(title: $0.title, value: $0.id) }
}

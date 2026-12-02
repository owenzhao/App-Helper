// MainAppView.swift
// 主界面显示在菜单栏弹出面板中。
import SwiftUI

/// 弹出面板的目标尺寸。
///
/// 屏幕可用高度不足时（例如屏幕本身较矮，或 Dock 占位较大），
/// 面板需要整体缩短，否则底部会压到 Dock 上、最后一行被裁掉。
/// 用 ObservableObject 持有，是为了让 AppDelegate 调整尺寸时
/// 不必重建 hosting controller，从而保留 `currentTab` 等视图状态。
final class PopoverSizing: ObservableObject {
  @Published var contentSize: CGSize

  init(contentSize: CGSize) {
    self.contentSize = contentSize
  }
}

struct MainAppView: View {
  @ObservedObject var sizing: PopoverSizing
  @StateObject private var logProvider = LogProvider.shared
  @State private var currentTab: AHTab = .rules

  let onCheckForUpdates: () -> Void
  let onQuit: () -> Void

  var body: some View {
    VStack(spacing: 0) {
      HStack {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
          Text("App Helper")
            .font(.headline)
          if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
            Text(version)
              .font(.caption)
              .foregroundStyle(.secondary)
          }
        }
        Spacer()
        Picker(selection: $currentTab) {
          ForEach(AHTab.allCases) { tab in
            Text(tab.localizedString).tag(tab)
          }
        } label: {
          EmptyView()
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 12)

      Divider()

      Group {
        switch currentTab {
        case .rules:
          RulesView()
        case .logs:
          LogView()
            .environment(\.managedObjectContext, logProvider.container.viewContext)
        case .advanced:
          AdvancedView()
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)

      Divider()

      HStack {
        Button(action: RulesView.toggleSystemAppearance) {
          Image(systemName: "circle.lefthalf.filled")
        }
        .help(NSLocalizedString("Toggle System Color Theme", comment: "Menu item to toggle system appearance"))

        Spacer()

        Button("Check for Updates…", action: onCheckForUpdates)
        Button("Quit", action: onQuit)
      }
      .buttonStyle(.borderless)
      .padding(.horizontal, 16)
      .padding(.vertical, 10)
    }
    .frame(width: sizing.contentSize.width, height: sizing.contentSize.height)
  }
}

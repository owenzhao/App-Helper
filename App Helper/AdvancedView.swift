//
//  AdvancedView.swift
//  App Helper
//
//  Created by zhaoxin on 2026/12/2.
//

import SwiftUI

// MARK: - Advanced View

struct AdvancedView: View {
  private static let hiderURL = URL(string: "https://github.com/consolelabs/hidden")!

  var body: some View {
    Form {
      transparencyIndicatorSection
    }
    .formStyle(.grouped)
    .frame(minWidth: 560, minHeight: 520)
  }
}

// MARK: - Sections
private extension AdvancedView {
  /// macOS 27.3 起新增的「应用控制透明度指示器」：当一个 App 通过「系统与 App 保护覆盖」
  /// 控制另一个 App 时，菜单栏会常驻一个活动指示。
  ///
  /// 系统不允许移除它，但允许改变位置；菜单栏空间不足时，它也会和其它图标一起被折叠。
  /// 所以这里不再自己实现隐藏，而是推荐用户用菜单栏折叠工具把它收进折叠区。
  private var transparencyIndicatorSection: some View {
    Section {
      VStack(alignment: .leading, spacing: 8) {
        Text(NSLocalizedString(
          "Starting with macOS 27.3, the menu bar keeps an activity indicator while an app controls another app through System & App Protection Override. It can’t be removed, but it can be moved, and it folds away with the other icons when the menu bar runs out of room. A menu bar hider is the simplest way to keep it out of sight.",
          comment: "Advanced section explaining the macOS 27.3 transparency indicator"
        ))
        .fixedSize(horizontal: false, vertical: true)

        HStack(spacing: 4) {
          Text(NSLocalizedString("Recommended:", comment: "Label before the recommended menu bar hider link"))
          Link(destination: Self.hiderURL) {
            Text(verbatim: "github.com/consolelabs/hidden")
          }
        }
      }
      .padding(.vertical, 2)
    } header: {
      Text("Transparency Indicator", comment: "Advanced section header")
    }
  }
}

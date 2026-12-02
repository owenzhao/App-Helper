//
//  AdvancedView.swift
//  App Helper
//
//  Created by zhaoxin on 2026/12/2.
//

import AppKit
import SwiftUI

// MARK: - Transparency Indicator

/// macOS 27.3 起新增的「应用控制透明度指示器」：当一个 App 通过「系统与 App 保护覆盖」
/// 控制另一个 App 时，菜单栏会常驻一个蓝色胶囊。
///
/// 系统没有提供关闭开关，社区方案是关掉两层东西：
/// 1. 不让 liveactivitiesd 为 AXVisualSupportAgent 发放 Live Activity（蓝色胶囊本身）；
/// 2. 隐藏 AXVisualSupportAgent 自己的菜单栏状态项（beta 3 之后残留的白色小图标）。
///
/// 两处都是当前用户自己的偏好，不需要管理员权限，但都要重启 Mac 才会生效。
enum TransparencyIndicator {
  /// liveactivitiesd 的授权记录：0 = 不允许该 App 发起 Live Activity。
  private static let liveActivitiesDomain = "com.apple.liveactivitiesd"
  /// 发起 Live Activity 的系统组件。
  private static let agentID = "com.apple.accessibility.AXVisualSupportAgent"
  /// AXVisualSupportAgent 自己的偏好域，存放菜单栏状态项的可见性。
  private static let agentDomain = "com.apple.accessibility.AXVisualSupportAgent"
  /// 菜单栏状态项的可见性键。
  private static let statusItemKey = "NSStatusItem VisibleCC Item-0"

  /// 该指示器从 macOS 27.3 开始存在，更低的版本没有可关的东西。
  static let minimumVersion = OperatingSystemVersion(majorVersion: 27, minorVersion: 3, patchVersion: 0)

  static var isSupported: Bool {
    ProcessInfo.processInfo.isOperatingSystemAtLeast(minimumVersion)
  }

  /// 读取当前状态。两处都关掉才算隐藏。
  static func isHidden() -> Bool {
    let liveActivity = shellStatus("/usr/bin/defaults read \(liveActivitiesDomain) AppAuthorizationRecords")
    let statusItem = shellStatus("/usr/bin/defaults -currentHost read \(agentDomain)")

    let liveActivityOff = boolValue(in: liveActivity.output, key: agentID) == false
    let statusItemOff = boolValue(in: statusItem.output, key: statusItemKey) == false

    return liveActivityOff && statusItemOff
  }

  /// 写入或恢复开关。
  /// - Returns: 成功返回 nil，失败返回错误描述。
  static func setHidden(_ hidden: Bool) -> String? {
    let commands: [String]
    if hidden {
      commands = [
        "/usr/bin/defaults write \(liveActivitiesDomain) AppAuthorizationRecords -dict-add \(agentID) -int 0",
        "/usr/bin/defaults -currentHost write \(agentDomain) \"\(statusItemKey)\" -bool false"
      ]
    } else {
      commands = [
        "/usr/bin/defaults write \(liveActivitiesDomain) AppAuthorizationRecords -dict-add \(agentID) -int 1",
        "/usr/bin/defaults -currentHost delete \(agentDomain) \"\(statusItemKey)\""
      ]
    }

    for command in commands {
      let result = shellStatus(command)
      if result.status != 0 {
        return result.output.trimmingCharacters(in: .whitespacesAndNewlines)
      }
    }

    return nil
  }

  /// 从 `defaults read` 的输出里取布尔值，形如 `"key" = 0;`。
  private static func boolValue(in output: String, key: String) -> Bool? {
    guard let range = output.range(of: "\"\(key)\" = ") else { return nil }
    let digits = output[range.upperBound...].prefix { $0.isNumber }
    guard let value = Int(digits) else { return nil }
    return value != 0
  }
}

// MARK: - Advanced View

struct AdvancedView: View {
  @State private var hideIndicator = false
  @State private var isWorking = false
  @State private var notice: AdvancedNotice?

  var body: some View {
    Form {
      transparencyIndicatorSection
    }
    .formStyle(.grouped)
    .frame(minWidth: 560, minHeight: 520)
    .onAppear {
      hideIndicator = TransparencyIndicator.isHidden()
    }
    .alert(item: $notice) { notice in
      Alert(
        title: Text(notice.title),
        message: Text(notice.message),
        dismissButton: Alert.Button.default(Text("OK", comment: "OK button"))
      )
    }
  }
}

// MARK: - Sections
private extension AdvancedView {
  private var transparencyIndicatorSection: some View {
    Section {
      AHRuleToggle(
        title: NSLocalizedString("Hide Transparency Indicator", comment: "Toggle to hide the macOS transparency indicator"),
        subtitle: NSLocalizedString(
          "Hides the blue indicator that appears when an app controls another app. Takes effect after you log out or restart the Mac.",
          comment: "Toggle subtitle explaining the transparency indicator"
        ),
        systemImage: "eye.slash",
        isOn: Binding(
          get: { hideIndicator },
          set: { newValue in
            guard newValue != hideIndicator else { return }
            apply(hidden: newValue)
          }
        )
      )
      .disabled(isWorking || TransparencyIndicator.isSupported == false)
    } header: {
      Text("Transparency Indicator", comment: "Advanced section header")
    } footer: {
      if TransparencyIndicator.isSupported == false {
        Text("This feature requires macOS 27.3 or later.", comment: "Advanced section footer when the system is too old")
      }
    }
  }
}

// MARK: - Actions
private extension AdvancedView {
  private func apply(hidden: Bool) {
    isWorking = true

    // 提权会弹出系统授权面板，放到后台线程执行，避免界面卡住
    DispatchQueue.global().async {
      let error = TransparencyIndicator.setHidden(hidden)

      DispatchQueue.main.async {
        isWorking = false
        hideIndicator = TransparencyIndicator.isHidden()

        if let error {
          addLog(String.localizedStringWithFormat(
            NSLocalizedString("Can not update the transparency indicator: %@", comment: "Log entry when the transparency indicator operation failed"),
            error
          ))

          notice = AdvancedNotice(
            title: NSLocalizedString("Operation Failed", comment: "Alert title when the advanced operation failed"),
            message: error.isEmpty
              ? NSLocalizedString("The administrator password was not accepted, or the change could not be applied.", comment: "Alert message when the advanced operation failed")
              : error
          )
          return
        }

        addLog(hidden
          ? NSLocalizedString("Hid the transparency indicator.", comment: "Log entry after hiding the transparency indicator")
          : NSLocalizedString("Restored the transparency indicator.", comment: "Log entry after restoring the transparency indicator"))

        notice = AdvancedNotice(
          title: NSLocalizedString("Log Out or Restart", comment: "Alert title asking the user to log out or restart the Mac"),
          message: NSLocalizedString("Log out or restart your Mac to apply this change.", comment: "Alert message asking the user to log out or restart the Mac")
        )
      }
    }
  }

  private func addLog(_ text: String) {
    let moc = LogProvider.shared.container.viewContext
    let log = AHLog(context: moc)
    log.createdDate = Date()
    log.text = text

    do {
      try moc.save()
    } catch {
      print(error)
    }
  }
}

// MARK: - Supporting Types

private struct AdvancedNotice: Identifiable {
  let id = UUID()
  let title: String
  let message: String
}

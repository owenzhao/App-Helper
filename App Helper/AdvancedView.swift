//
//  AdvancedView.swift
//  App Helper
//
//  Created by zhaoxin on 2026/12/2.
//

import AppKit
import SwiftUI

// MARK: - Transparency Indicator

/// macOS 27.3 起新增的「应用控制透明度指示器」：当 App 读取屏幕或剪贴板时，
/// 屏幕顶部会出现一个蓝色指示器。系统没有提供关闭开关，只能改写 FeatureFlags
/// 里 TCC 域的默认值，写入后需要重启 Mac 才会生效。
enum TransparencyIndicator {
  static let domain = "/Library/Preferences/FeatureFlags/Domain/TCC"
  static let key = "AX_TRANSPARENCY_INDICATOR"

  /// 该指示器从 macOS 27.3 开始存在，更低的版本没有开关可写。
  static let minimumVersion = OperatingSystemVersion(majorVersion: 27, minorVersion: 3, patchVersion: 0)

  static var isSupported: Bool {
    ProcessInfo.processInfo.isOperatingSystemAtLeast(minimumVersion)
  }

  /// 读取开关当前的状态。读取不需要管理员权限。
  static func isHidden() -> Bool {
    let result = shellStatus("/usr/bin/defaults read \(domain) \(key)")

    if result.status == 0 {
      // 输出形如 { Enabled = 0; }
      let output = result.output.lowercased()
      guard let range = output.range(of: "enabled = ") else { return false }
      return output[range.upperBound...].prefix { $0 == "0" || $0 == "1" } == "0"
    }

    // 键或域不存在，说明系统保持默认行为，也就是指示器仍然显示
    return false
  }

  /// 写入或删除开关，需要管理员权限。
  /// - Returns: 成功返回 nil，失败返回错误描述。
  static func setHidden(_ hidden: Bool) -> String? {
    let command: String
    if hidden {
      command = """
      /bin/mkdir -p /Library/Preferences/FeatureFlags/Domain && \
      /usr/bin/defaults write \(domain) \(key) -dict Enabled -bool false
      """
    } else {
      command = "/usr/bin/defaults delete \(domain) \(key)"
    }

    let script = "do shell script \"\(escapeForAppleScript(command))\" with administrator privileges"
    let result = runOsascript(script)

    if result.status == 0 { return nil }

    // 删除一个本来就不存在的键不算失败
    if hidden == false, result.output.contains("Could not find key") { return nil }

    return result.output.trimmingCharacters(in: .whitespacesAndNewlines)
  }

  /// AppleScript 字符串字面量里的转义
  private static func escapeForAppleScript(_ value: String) -> String {
    value
      .replacingOccurrences(of: "\\", with: "\\\\")
      .replacingOccurrences(of: "\"", with: "\\\"")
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
          "Hides the blue indicator that appears when an app reads your screen or clipboard. Asks for your administrator password and takes effect after you restart the Mac.",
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
          title: NSLocalizedString("Restart Required", comment: "Alert title asking the user to restart the Mac"),
          message: NSLocalizedString("Restart your Mac to apply this change.", comment: "Alert message asking the user to restart the Mac")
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

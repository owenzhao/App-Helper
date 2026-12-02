//
//  App_HelperApp.swift
//  App Helper
//
//  Created by zhaoxin on 2022/12/11.
//

import AppKit
import Defaults
import ServiceManagement
import Sparkle
import SwiftUI

class AppDelegate: NSObject, NSApplicationDelegate {
  private var statusItem: NSStatusItem?
  private let popover = NSPopover()
  private var watcher = SystemWatcher.shared

  /// 弹出面板的静态尺寸参数。
  private enum PopoverLayout {
    static let width: CGFloat = 560
    static let preferredHeight: CGFloat = 700
    /// 面板与屏幕边缘之间的最小留白。
    static let margin: CGFloat = 8
    /// macOS 26 起的 NSPopover 会在内容之外再包一圈系统内边距（约 13pt/边）。
    static let systemChrome: CGFloat = 26
  }

  private lazy var popoverSizing = PopoverSizing(
    contentSize: CGSize(width: PopoverLayout.width, height: PopoverLayout.preferredHeight)
  )

  private var hasBrewUpdates = false
  private var timer: Timer?
  private var showBrewUpdates = false

  private let shortcutManager = GlobalShortcutManager()
  private var observationTasks: [Task<Void, Never>] = []
  private let updaterController = SPUStandardUpdaterController(
    startingUpdater: true,
    updaterDelegate: nil,
    userDriverDelegate: nil
  )

  func registerObserver() {
    // Register current values at launch
    syncShortcuts()

    // Start per-key observation tasks using the new Defaults.updates API
    startObservationTasks()
  }

  private func syncShortcuts() {
    shortcutManager.registerSleepShortcut(
      Defaults[.enableSleepWatching] ? Defaults[.sleepShortcut] : ""
    )
    shortcutManager.registerLockScreenShortcut(
      Defaults[.enableLockScreenShortcut] ? Defaults[.lockScreenShortcut] : ""
    )
    shortcutManager.setEnabled(Defaults[.enableSleepWatching] || Defaults[.enableLockScreenShortcut])
  }

  private func startObservationTasks() {
    // Cancel any existing tasks first to avoid duplication
    cancelObservationTasks()

    // Sleep shortcut updates
    let sleepTask = Task { [weak self] in
      guard let self else { return }
      for await _ in Defaults.updates(.sleepShortcut, initial: false) {
        await MainActor.run {
          self.syncShortcuts()
        }
      }
    }

    // Enable sleep watching updates
    let enableTask = Task { [weak self] in
      guard let self else { return }
      for await _ in Defaults.updates(.enableSleepWatching, initial: false) {
        await MainActor.run {
          self.syncShortcuts()
        }
      }
    }

    // Lock screen shortcut updates
    let lockScreenTask = Task { [weak self] in
      guard let self else { return }
      for await _ in Defaults.updates(.lockScreenShortcut, initial: false) {
        await MainActor.run {
          self.syncShortcuts()
        }
      }
    }

    // Enable lock screen shortcut updates
    let enableLockScreenTask = Task { [weak self] in
      guard let self else { return }
      for await _ in Defaults.updates(.enableLockScreenShortcut, initial: false) {
        await MainActor.run {
          self.syncShortcuts()
        }
      }
    }

    // Auto start preference updates
    let autoStartTask = Task { [weak self] in
      guard let self else { return }
      for await _ in Defaults.updates(.autoLaunchWhenLogin, initial: false) {
        await MainActor.run {
          self.setAutoStart()
        }
      }
    }

    observationTasks.append(contentsOf: [sleepTask, enableTask, lockScreenTask, enableLockScreenTask, autoStartTask])
  }

  private func cancelObservationTasks() {
    for task in observationTasks {
      task.cancel()
    }
    observationTasks.removeAll()
  }

  func applicationWillFinishLaunching(_ notification: Notification) {
    registerNotification()
  }

  func applicationDidFinishLaunching(_ notification: Notification) {
    NSApp.setActivationPolicy(.accessory)
    HDRDisplayChangeNotifier.shared.start()
    setupMenubarTray()
    registerObserver()
    configurePopover()
  }

  func applicationWillTerminate(_ notification: Notification) {
    watcher.stopWatch()
    cancelObservationTasks()
    HDRDisplayChangeNotifier.shared.stop()
  }

  private func registerNotification() {
    NotificationCenter.default.addObserver(forName: .hasBrewUpdates, object: nil, queue: nil) { notification in
      if let userInfo = notification.userInfo as? [String: Bool], let hasBrewUpdates = userInfo["hasBrewUpdates"] {
        self.hasBrewUpdates = hasBrewUpdates
        self.setupMenubarTray()
      }
    }

    // HDR状态变化时更新菜单栏图标
    NotificationCenter.default.addObserver(forName: .ahHDRDisplayDidChange, object: nil, queue: nil) { [weak self] _ in
      self?.updateMenubarIconForHDR()
    }

    // 屏幕配置变化（换显示器、改分辨率、Dock 占位变化）时重算面板尺寸
    NotificationCenter.default.addObserver(
      forName: NSApplication.didChangeScreenParametersNotification,
      object: nil,
      queue: .main
    ) { [weak self] _ in
      self?.refreshPopoverSize()
    }
  }

  private func refreshPopoverSize() {
    let size = Self.preferredPopoverSize(for: statusItem?.button?.window?.screen)
    guard size != popoverSizing.contentSize else { return }
    popoverSizing.contentSize = size
    popover.contentSize = size
  }

  private func setAutoStart() {
#if !DEBUG
    let shouldEnable = Defaults[.autoLaunchWhenLogin]

    do {
      if shouldEnable {
        try SMAppService.mainApp.register()
      } else {
        try SMAppService.mainApp.unregister()
      }
    } catch {
      print(error)
    }
#endif
  }

  private func invalidateTimerIfNeeded() {
    if timer != nil {
      timer?.invalidate()
      timer = nil
    }
  }

  private func setupMenubarTray() {
    invalidateTimerIfNeeded()

    if self.statusItem == nil {
      self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    }

    guard let button = self.statusItem?.button else {
      fatalError()
    }

    // 设置按钮宽度以容纳文本
    button.controlSize = .regular

    button.target = self
    button.action = #selector(togglePopover(_:))

    if hasBrewUpdates {
      self.timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true, block: { [weak self] _ in
        guard let self else { return }
        self.showBrewUpdates.toggle()
        if self.showBrewUpdates {
          self.setMenuItemButtonTitle(button)
        } else {
          self.setMenuItemButtonImage(button)
        }
      })
    } else {
      // 检查HDR状态并更新图标
      updateMenubarIconForHDR()
    }
  }

  @objc private func togglePopover(_ sender: Any?) {
    guard let button = statusItem?.button else { return }
    if popover.isShown {
      popover.performClose(sender)
    } else {
      NSApp.activate(ignoringOtherApps: true)
      popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
      fitPopoverIntoVisibleArea()
      alignPopoverWithStatusItem(button)
      DispatchQueue.main.async { [weak self] in
        self?.popover.contentViewController?.view.window?.makeKey()
      }
      // 面板里的 HDR 状态会重新读取，这里同步一次菜单栏图标
      updateMenubarIconForHDR()
    }
  }

  // MARK: - 弹出面板

  private func configurePopover() {
    popover.behavior = .transient
    let size = Self.preferredPopoverSize()
    popoverSizing.contentSize = size
    popover.contentSize = size
    popover.contentViewController = NSHostingController(
      rootView: MainAppView(
        sizing: popoverSizing,
        onCheckForUpdates: { [weak self] in self?.checkForUpdates() },
        onQuit: { NSApp.terminate(nil) }
      )
    )
  }

  /// 按屏幕可见区域（菜单栏下方、Dock 上方）算出面板应有的高度。
  ///
  /// 固定 700pt 的面板在 1360×768 这类屏幕上会超出可用高度，
  /// 底部整块压在 Dock 上，页脚按钮被 Dock 图标糊住、最后一行规则被裁掉。
  private static func preferredPopoverSize(for screen: NSScreen? = nil) -> CGSize {
    let screen = screen ?? NSScreen.main
    let visible = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    let maxHeight = visible.height - PopoverLayout.systemChrome - PopoverLayout.margin
    let height = max(360, min(PopoverLayout.preferredHeight, maxHeight))
    return CGSize(width: PopoverLayout.width, height: height)
  }

  /// 面板所在屏幕的可用区域（不含菜单栏与 Dock）。
  private static func visibleFrame(for window: NSWindow?) -> NSRect {
    let screen = window?.screen ?? NSScreen.main
    return screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
  }

  /// 弹出后再按实际窗口位置收一次：不同系统版本给 NSPopover 加的系统内边距并不一致，
  /// 这里以窗口真实 bottom 为准，把超出可见区域的部分缩回去。
  private func fitPopoverIntoVisibleArea() {
    guard let window = popover.contentViewController?.view.window else { return }
    let visible = Self.visibleFrame(for: window)
    let overflow = visible.minY - window.frame.minY
    guard overflow > 0 else { return }

    let size = popoverSizing.contentSize
    let height = max(360, size.height - overflow)
    popoverSizing.contentSize = CGSize(width: size.width, height: height)
    popover.contentSize = popoverSizing.contentSize
  }

  /// 让面板正对菜单栏图标，而不是被系统摆到屏幕另一侧。
  ///
  /// NSPopover 默认会把面板甩到锚点的一侧，图标会落在面板外面；
  /// 这里改成以图标中心对齐面板中心，并夹在屏幕可见区域内。
  private func alignPopoverWithStatusItem(_ button: NSStatusBarButton) {
    guard let window = popover.contentViewController?.view.window,
          let buttonWindow = button.window
    else { return }

    let visible = Self.visibleFrame(for: window)
    let anchor = buttonWindow.convertToScreen(button.convert(button.bounds, to: nil))

    var origin = window.frame.origin
    origin.x = anchor.midX - window.frame.width / 2
    let maxX = visible.maxX - window.frame.width - PopoverLayout.margin
    let minX = visible.minX + PopoverLayout.margin
    origin.x = min(max(origin.x, minX), max(minX, maxX))
    window.setFrameOrigin(origin)
  }

  func checkForUpdates() {
    updaterController.checkForUpdates(nil)
  }

  private func setMenuItemButtonImage(_ button: NSStatusBarButton) {
    let image = NSImage(imageLiteralResourceName: getMenuItemImageName())
    button.image = image
    button.title = ""
  }

  private func getMenuItemImageName() -> String {
#if DEBUG
    return "lion_menubar_beta"
#else
    return "lion_menubar"
#endif
  }

  private func setMenuItemButtonTitle(_ button: NSStatusBarButton) {
    button.image = nil
    button.title = "🍺"
  }

  // 根据HDR状态更新菜单栏图标
  private func updateMenubarIconForHDR() {
    guard let button = statusItem?.button else { return }

    // 如果有brew更新显示，暂时跳过
    if hasBrewUpdates { return }

    if HDRReader.isHDROn() {
      button.image = nil
      button.title = "HDR"
    } else {
      button.title = ""
      let image = NSImage(imageLiteralResourceName: getMenuItemImageName())
      button.image = image
    }
  }
}

@main
struct App_HelperApp: App {
  @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate

  var body: some Scene {
    Settings {
      EmptyView()
    }
    .commands {
      CommandGroup(after: .appInfo) {
        Button(NSLocalizedString("Check for Updates…", comment: "Check for updates menu item")) {
          appDelegate.checkForUpdates()
        }
      }
      CommandGroup(replacing: .newItem) {
        // 留空，这样就移除了新建相关的菜单项
      }
    }
  }
}

/*
 <a href="https://www.flaticon.com/free-icons/lion" title="lion icons">Lion icons created by justicon - Flaticon</a>
 <a href="https://www.flaticon.com/free-icons/lion" title="lion icons">Lion icons created by Freepik - Flaticon</a>
 */

enum AHTab: String, CaseIterable, Identifiable {
  case rules
  case logs
  case advanced

  var id: Self { self }

  var localizedString: String {
    switch self {
    case .rules:
      return NSLocalizedString("Rules", comment: "Rules tab title")
    case .logs:
      return NSLocalizedString("Logs", comment: "Logs tab title")
    case .advanced:
      return NSLocalizedString("Advanced", comment: "Advanced tab title")
    }
  }
}

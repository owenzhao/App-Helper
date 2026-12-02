//
//  Shell.swift
//  App Helper
//
//  Created by zhaoxin on 2022/12/11.
//

import Foundation

@discardableResult
func shell(_ command: String, timeout: TimeInterval = 600) -> String {
  let task = Process()
  let pipe = Pipe()
  task.standardOutput = pipe
  task.standardError = pipe
  task.arguments = ["-c", command]
  task.launchPath = "/bin/zsh"
  task.standardInput = nil

  // 在主队列之外异步启动
  task.launch()

  // 使用 DispatchGroup + DispatchSemaphore 实现超时控制
  let group = DispatchGroup()
  var output: String = ""

  group.enter()

  DispatchQueue.global().async {
    if let data = try? pipe.fileHandleForReading.readToEnd() {
      output = String(data: data, encoding: .utf8) ?? ""
    }
    group.leave()
  }

  // 等待 group，带超时
  let waitResult = group.wait(timeout: .now() + timeout)
  if waitResult == .timedOut {
    // 超时之后杀死 task
    if task.isRunning {
      task.terminate()
    }
    return NSLocalizedString("Operation timeout", comment: "Shell operation takes too long time.") // "执行超时"
  }

  return output
}

/// shell 命令的执行结果，带退出码。
struct ShellResult {
  let status: Int32
  let output: String
}

/// 执行命令并返回退出码。判断「键/文件是否存在」这类场景需要退出码，`shell` 拿不到。
func shellStatus(_ command: String, timeout: TimeInterval = 600) -> ShellResult {
  let task = Process()
  let pipe = Pipe()
  task.standardOutput = pipe
  task.standardError = pipe
  task.arguments = ["-c", command]
  task.launchPath = "/bin/zsh"
  task.standardInput = nil

  task.launch()

  let group = DispatchGroup()
  var output: String = ""

  group.enter()

  DispatchQueue.global().async {
    if let data = try? pipe.fileHandleForReading.readToEnd() {
      output = String(data: data, encoding: .utf8) ?? ""
    }
    group.leave()
  }

  let waitResult = group.wait(timeout: .now() + timeout)
  if waitResult == .timedOut {
    if task.isRunning {
      task.terminate()
    }
    return ShellResult(
      status: -1,
      output: NSLocalizedString("Operation timeout", comment: "Shell operation takes too long time.")
    )
  }

  task.waitUntilExit()

  return ShellResult(status: task.terminationStatus, output: output)
}

/// 直接以参数方式调用 osascript，避免命令经过 shell 时的引号转义问题。
func runOsascript(_ script: String, timeout: TimeInterval = 300) -> ShellResult {
  let task = Process()
  let pipe = Pipe()
  task.standardOutput = pipe
  task.standardError = pipe
  task.launchPath = "/usr/bin/osascript"
  task.arguments = ["-e", script]

  do {
    try task.run()
  } catch {
    return ShellResult(status: -1, output: error.localizedDescription)
  }

  let group = DispatchGroup()
  var output: String = ""

  group.enter()

  DispatchQueue.global().async {
    if let data = try? pipe.fileHandleForReading.readToEnd() {
      output = String(data: data, encoding: .utf8) ?? ""
    }
    group.leave()
  }

  let waitResult = group.wait(timeout: .now() + timeout)
  if waitResult == .timedOut {
    if task.isRunning {
      task.terminate()
    }
    return ShellResult(
      status: -1,
      output: NSLocalizedString("Operation timeout", comment: "Shell operation takes too long time.")
    )
  }

  task.waitUntilExit()

  return ShellResult(status: task.terminationStatus, output: output)
}

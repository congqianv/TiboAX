import Cocoa

final class Controller: NSObject, NSApplicationDelegate {
  let overlay = Overlay()
  lazy var editor = PictureEditor { [weak self] in self?.overlay.applyPictures($0) }
  let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  let state = NSMenuItem(title: "等待 Codex", action: nil, keyEquivalent: "")
  var detector: Detector?
  var pid: pid_t?
  var paused = false
  var lastRead = 0.0
  var trusted = false
  var timer: Timer?
  func applicationDidFinishLaunching(_ notification: Notification) {
    item.button?.title = "Tibo"
    let menu = NSMenu()
    menu.addItem(state)
    menu.addItem(withTitle: "自定义图片…", action: #selector(editPictures), keyEquivalent: ",").target = self
    menu.addItem(withTitle: "暂停", action: #selector(toggle(_:)), keyEquivalent: "").target = self
    menu.addItem(
      withTitle: "退出 Tibo", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    item.menu = menu
    trusted = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(refresh), name: NSWorkspace.didActivateApplicationNotification,
      object: nil)
    Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in self.refresh() }
    refresh()
  }
  @objc func editPictures() { editor.show() }
  @objc func toggle(_ sender: NSMenuItem) {
    paused.toggle()
    sender.title = paused ? "继续" : "暂停"
    refresh()
  }
  func status(_ text: String) {
    if state.title != text {
      state.title = text
      print(text)
      fflush(stdout)
    }
  }
  @objc func refresh() {
    trusted = AXIsProcessTrusted()
    guard trusted, !paused, let app = NSWorkspace.shared.frontmostApplication,
      app.bundleIdentifier == "com.openai.codex"
    else {
      timer?.invalidate()
      timer = nil
      detector = nil
      pid = nil
      overlay.hide()
      status(!trusted ? "请开启辅助功能权限" : paused ? "已暂停" : "等待 Codex")
      return
    }
    if pid != app.processIdentifier {
      pid = app.processIdentifier
      detector = Detector(pid: app.processIdentifier)
      timer?.invalidate()
      timer = Timer.scheduledTimer(withTimeInterval: 1 / 60, repeats: true) { _ in self.tick() }
      tick()
    }
  }
  func tick() {
    let now = ProcessInfo.processInfo.systemUptime
    if let p = detector?.read() {
      lastRead = now
      if let prev = overlay.last, prev.frame == p.frame, prev.level == p.level,
        prev.thumb == p.thumb, prev.model == p.model
      {
        return
      }
      overlay.show(p)
      status("已同步 · 第 \(p.level+1) 档")
    } else if now - lastRead > 0.11 {
      if overlay.last != nil { overlay.hide() }
      status("等待四档滑块")
    }
  }
}
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let controller = Controller()
app.delegate = controller
app.run()

import Cocoa
import ImageIO
import UniformTypeIdentifiers

struct Pictures {
  static let titles = ["轻度", "中", "高", "极高", "Max", "Ultra"]
  static let file = URL.applicationSupportDirectory.appending(path: "TiboAX/Pictures.plist")
  static let defaults: [CGImage] = {
    let url = Bundle.main.url(forResource: "levels", withExtension: "png")!
    let sprite = CGImageSourceCreateImageAtIndex(
      CGImageSourceCreateWithURL(url as CFURL, nil)!, 0, nil)!
    let side = sprite.width / 3
    return titles.indices.map { i in
      sprite.cropping(to: CGRect(x: i % 3 * side, y: i / 3 * side, width: side, height: side))!
    }
  }()

  private var custom: [String: Data]
  init(file: URL = file) {
    custom =
      (try? PropertyListDecoder().decode([String: Data].self, from: Data(contentsOf: file))) ?? [:]
  }

  func image(_ i: Int) -> CGImage {
    if let data = custom[String(i)], let source = CGImageSourceCreateWithData(data as CFData, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
    {
      return image
    }
    return Self.defaults[i]
  }

  mutating func replace(_ i: Int, with url: URL) throws {
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: 1280,
    ]
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
      let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    else { throw CocoaError(.fileReadCorruptFile) }
    let side = min(image.width, image.height)
    let rect = CGRect(
      x: (image.width - side) / 2, y: (image.height - side) / 2, width: side, height: side)
    guard let square = image.cropping(to: rect),
      let png = NSBitmapImageRep(cgImage: square).representation(using: .png, properties: [:])
    else { throw CocoaError(.fileReadCorruptFile) }
    custom[String(i)] = png
  }

  mutating func reset() { custom.removeAll() }

  func save(to url: URL = file) throws {
    let fm = FileManager.default
    if custom.isEmpty {
      if fm.fileExists(atPath: url.path) { try fm.removeItem(at: url) }
      return
    }
    try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try PropertyListEncoder().encode(custom).write(to: url, options: .atomic)
  }
}

final class PictureEditor: NSObject {
  private let window = NSWindow(
    contentRect: NSRect(x: 0, y: 0, width: 844, height: 270),
    styleMask: [.titled, .closable], backing: .buffered, defer: false)
  private var draft = Pictures()
  private var previews = [NSImageView]()
  private let apply: (Pictures) -> Void

  init(apply: @escaping (Pictures) -> Void) {
    self.apply = apply
    super.init()
    window.title = "自定义图片"
    window.isReleasedWhenClosed = false
    window.center()
    let content = window.contentView!
    let note = NSTextField(labelWithString: "按档位选择图片。图片将居中裁成正方形，保存后立即生效。")
    note.textColor = .secondaryLabelColor
    note.frame = NSRect(x: 22, y: 228, width: 532, height: 20)
    content.addSubview(note)
    for (i, name) in Pictures.titles.enumerated() {
      let x = 22 + i * 136
      let label = NSTextField(labelWithString: name)
      label.font = .boldSystemFont(ofSize: 14)
      label.alignment = .center
      label.frame = NSRect(x: x, y: 200, width: 120, height: 20)
      content.addSubview(label)
      let preview = NSImageView(frame: NSRect(x: x, y: 80, width: 120, height: 116))
      preview.imageScaling = .scaleProportionallyUpOrDown
      preview.wantsLayer = true
      preview.layer?.cornerRadius = 10
      preview.layer?.masksToBounds = true
      previews.append(preview)
      content.addSubview(preview)
      let button = NSButton(title: "选择图片…", target: self, action: #selector(choose(_:)))
      button.tag = i
      button.frame = NSRect(x: x, y: 50, width: 120, height: 26)
      content.addSubview(button)
    }
    let reset = NSButton(title: "全部恢复默认", target: self, action: #selector(restore))
    reset.frame = NSRect(x: 18, y: 12, width: 128, height: 30)
    let cancel = NSButton(title: "取消", target: window, action: #selector(NSWindow.performClose(_:)))
    cancel.keyEquivalent = "\u{1b}"
    cancel.frame = NSRect(x: 652, y: 12, width: 84, height: 30)
    let save = NSButton(title: "保存", target: self, action: #selector(saveChanges))
    save.keyEquivalent = "\r"
    save.frame = NSRect(x: 738, y: 12, width: 84, height: 30)
    for button in [reset, cancel, save] { content.addSubview(button) }
  }

  func show() {
    if !window.isVisible {
      draft = Pictures()
      refresh()
    }
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
  }

  private func refresh() {
    for (i, view) in previews.enumerated() {
      view.image = NSImage(cgImage: draft.image(i), size: NSSize(width: 116, height: 116))
    }
  }

  @objc private func choose(_ sender: NSButton) {
    let panel = NSOpenPanel()
    panel.title = "选择「\(Pictures.titles[sender.tag])」图片"
    panel.allowedContentTypes = [.png, .jpeg, .heic, .webP, .tiff]
    panel.beginSheetModal(for: window) { result in
      guard result == .OK, let url = panel.url else { return }
      do {
        try self.draft.replace(sender.tag, with: url)
        self.refresh()
      } catch { NSAlert(error: error).runModal() }
    }
  }

  @objc private func restore() {
    draft.reset()
    refresh()
  }

  @objc private func saveChanges() {
    do {
      try draft.save()
      apply(draft)
      window.close()
    } catch { NSAlert(error: error).runModal() }
  }
}

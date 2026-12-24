import Cocoa

final class Overlay {
  let panel = NSPanel(
    contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
    defer: false)
  let root = CALayer(), title = CATextLayer(), model = CATextLayer(),
    reset = CATextLayer()
  let track = CALayer(), knob = CALayer()
  let photos = CALayer(), bg = CAGradientLayer(), cutout = CAShapeLayer()
  var last: Picker?
  let colors: [CGColor] = [0x91ceff, 0x91ffc0, 0xdfabff, 0xffda59].map { (hex: Int) in
    let r = CGFloat(hex >> 16)
    let g = CGFloat((hex >> 8) & 255)
    let b = CGFloat(hex & 255)
    return NSColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: 1).cgColor
  }

  init() {
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.ignoresMouseEvents = true
    panel.hasShadow = false
    panel.level = .floating
    panel.collectionBehavior = [.fullScreenAuxiliary, .ignoresCycle, .transient]
    panel.contentView!.layer = root
    panel.contentView!.wantsLayer = true
    root.cornerRadius = 15
    root.masksToBounds = true
    root.borderWidth = 0.6
    root.borderColor = NSColor.white.withAlphaComponent(0.19).cgColor
    bg.colors = [
      NSColor(white: 0.09, alpha: 1).cgColor,
      NSColor(srgbRed: 0.31, green: 0.22, blue: 0.16, alpha: 1).cgColor,
    ]
    bg.startPoint = CGPoint(x: 0, y: 0.5)
    bg.endPoint = CGPoint(x: 1, y: 0.5)
    // Leave the real Fast control visible, including hover and selected state.
    cutout.fillRule = .evenOdd
    bg.mask = cutout
    root.addSublayer(bg)
    root.addSublayer(photos)
    let fade = CAGradientLayer()
    fade.colors = [NSColor.clear.cgColor, NSColor.black.cgColor]
    fade.startPoint = CGPoint(x: 0, y: 0.5)
    fade.endPoint = CGPoint(x: 0.34, y: 0.5)
    fade.frame = CGRect(x: 0, y: 0, width: 96, height: 96)
    photos.mask = fade
    let sprite = NSImage(contentsOf: Bundle.main.url(forResource: "levels", withExtension: "png")!)!
      .cgImage(forProposedRect: nil, context: nil, hints: nil)!
    for i in 0..<4 {
      let layer = CALayer()
      layer.contents = sprite
      layer.contentsRect = CGRect(
        x: Double(i % 2) / 2, y: Double(1 - i / 2) / 2, width: 0.5, height: 0.5)
      layer.frame = fade.frame
      photos.addSublayer(layer)
    }
    title.font = NSFont.systemFont(ofSize: 18, weight: .bold)
    title.fontSize = 18
    title.contentsScale = 2
    title.frame = CGRect(x: 34, y: 65, width: 112, height: 24)
    for text in [reset, model] {
      text.foregroundColor = NSColor.white.withAlphaComponent(0.91).cgColor
      text.contentsScale = 2
      text.font = NSFont.systemFont(ofSize: 16)
      text.fontSize = 16
      text.alignmentMode = .center
      text.shadowRadius = 2
      text.shadowOpacity = 0.6
      text.shadowOffset = CGSize(width: 0, height: -1)
    }
    reset.string = "↺"
    model.fontSize = 12
    model.truncationMode = .end
    model.frame = CGRect(x: 9, y: 48, width: 148, height: 19)
    track.cornerRadius = 12
    track.backgroundColor = NSColor(white: 0.17, alpha: 0.64).cgColor
    track.borderWidth = 0.6
    track.borderColor = NSColor.white.withAlphaComponent(0.23).cgColor
    for layer in [reset, model, title, track] { root.addSublayer(layer) }
    for _ in 0..<4 {
      let dot = CALayer()
      dot.cornerRadius = 2
      dot.backgroundColor = NSColor.white.withAlphaComponent(0.48).cgColor
      track.addSublayer(dot)
    }
    knob.backgroundColor = NSColor.white.cgColor
    knob.cornerRadius = 14
    knob.shadowOpacity = 0.24
    knob.shadowRadius = 2
    knob.shadowOffset = CGSize(width: 0, height: -1)
    root.addSublayer(knob)
  }

  func show(_ p: Picker) {
    let f = p.frame
    let target = CGRect(
      x: f.minX, y: NSScreen.screens[0].frame.height - f.maxY, width: f.width, height: f.height)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    if panel.frame != target { panel.setFrame(target, display: true) }
    if bg.frame != root.bounds {
      bg.frame = root.bounds
      cutout.frame = bg.bounds
      let path = CGMutablePath()
      path.addRect(bg.bounds)
      path.addEllipse(in: CGRect(x: 5, y: f.height - 32, width: 24, height: 24))
      cutout.path = path
      photos.frame = CGRect(x: f.width - 96, y: 0, width: 96, height: 96)
    }
    reset.frame = CGRect(x: f.width - 31, y: 65, width: 22, height: 22)
    model.string = p.model + " ›"
    track.frame = CGRect(x: 12, y: 12, width: f.width - 24, height: 24)
    for (i, dot) in track.sublayers!.enumerated() {
      dot.frame = CGRect(x: 11 + p.step * CGFloat(i), y: 10, width: 4, height: 4)
    }
    knob.frame = CGRect(x: p.thumb - 14, y: 10, width: 28, height: 28)
    if last?.level != p.level {
      title.string = ["轻度", "中", "高", "极高"][p.level]
      title.foregroundColor = colors[p.level]
    }
    // Keep an opaque base under each blend to avoid dimming between portraits.
    let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    let position = reduced ? CGFloat(p.level) : min(3, max(0, (p.thumb - 25) / p.step))
    for (i, layer) in (photos.sublayers ?? []).enumerated() {
      let target = Float(min(1, max(0, position - CGFloat(i) + 1)))
      guard last != nil, !reduced else {
        layer.removeAllAnimations()
        layer.opacity = target
        continue
      }
      guard abs(layer.opacity - target) > 0.0001 else { continue }
      let current = layer.presentation()?.opacity ?? layer.opacity
      layer.opacity = target
      let fade = CABasicAnimation(keyPath: "opacity")
      fade.fromValue = current
      fade.toValue = target
      fade.duration = abs(current - target) > 0.55 ? 0.32 : 0.12
      fade.timingFunction = CAMediaTimingFunction(controlPoints: 0.22, 0.65, 0.32, 1)
      layer.add(fade, forKey: "blend")
    }
    CATransaction.commit()
    if !panel.isVisible { panel.orderFrontRegardless() }
    last = p
  }
  func hide() {
    if panel.isVisible { panel.orderOut(nil) }
    last = nil
  }
}

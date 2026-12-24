import Cocoa
import CoreImage

final class Overlay {
  let panel = NSPanel(
    contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered,
    defer: false)
  private let root = CALayer(), banner = CALayer(), portrait = CALayer()
  private let title = CATextLayer(), model = CATextLayer()
  private let backdrop = CALayer(), vignette = CAGradientLayer()
  private let background = CAGradientLayer(), mask = CAGradientLayer()
  private let openings = CAShapeLayer()
  private var images = [(portrait: CGImage, backdrop: CGImage)]()
  private(set) var last: Picker?
  private let colors: [CGColor] = [0x91ceff, 0x91ffc0, 0xdfabff, 0x78caff, 0xffda59, 0xc091ff].map {
    (hex: Int) in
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
    root.addSublayer(banner)
    banner.masksToBounds = true
    banner.cornerRadius = 15
    banner.borderWidth = 0.5
    banner.borderColor = NSColor.white.withAlphaComponent(0.16).cgColor
    openings.fillRule = .evenOdd
    openings.contentsScale = 2
    banner.mask = openings
    backdrop.backgroundColor = NSColor.black.cgColor
    background.colors = [0.83, 0.69, 0.46, 0.02, 0.15].map {
      NSColor(white: 0.03, alpha: $0).cgColor
    }
    background.locations = [0, 0.3, 0.49, 0.7, 1]
    background.startPoint = CGPoint(x: 0, y: 0.5)
    background.endPoint = CGPoint(x: 1, y: 0.5)
    vignette.colors = [0.87, 0.52, 0.0].map { NSColor(white: 0.02, alpha: $0).cgColor }
    vignette.locations = [0, 0.24, 0.54]
    mask.colors = [0, 0.15, 1, 1, 0.25, 0].map { NSColor(white: 0, alpha: $0).cgColor }
    mask.locations = [0, 0.12, 0.35, 0.72, 0.94, 1]
    mask.startPoint = CGPoint(x: 0, y: 0.5)
    mask.endPoint = CGPoint(x: 1, y: 0.5)
    let bottomFade = CAGradientLayer()
    bottomFade.frame = CGRect(x: 0, y: 0, width: 108, height: 108)
    bottomFade.colors = [NSColor.clear.cgColor, NSColor.black.cgColor]
    bottomFade.startPoint = CGPoint(x: 0.5, y: 0)
    bottomFade.endPoint = CGPoint(x: 0.5, y: 0.21)
    mask.mask = bottomFade
    portrait.mask = mask
    title.font = NSFont.systemFont(ofSize: 18, weight: .bold)
    title.fontSize = 18
    title.contentsScale = 2
    model.foregroundColor = NSColor.white.withAlphaComponent(0.91).cgColor
    model.contentsScale = 2
    model.font = NSFont.systemFont(ofSize: 12)
    model.fontSize = 12
    model.truncationMode = .end
    for layer in [backdrop, portrait, background, vignette, title, model] {
      banner.addSublayer(layer)
    }
    applyPictures(Pictures())
  }

  func applyPictures(_ pictures: Pictures) {
    // Precompute small blurred backdrops once, outside the slider polling loop.
    let context = CIContext()
    images = Pictures.titles.indices.map { i in
      let image = pictures.image(i)
      let source = CIImage(cgImage: image).transformed(
        by: CGAffineTransform(
          scaleX: 148 / CGFloat(image.width), y: 80 / CGFloat(image.height)))
      let blur = source.clampedToExtent().applyingGaussianBlur(sigma: 10)
      return (
        image,
        context.createCGImage(blur, from: CGRect(x: 0, y: 0, width: 148, height: 80)) ?? image
      )
    }
    if let last {
      portrait.contents = images[last.level].portrait
      backdrop.contents = images[last.level].backdrop
    }
  }

  func show(_ p: Picker) {
    let f = p.frame
    // Reserve the full portrait above the rail. Native controls keep their own coordinates.
    let height: CGFloat = 138
    let target = CGRect(
      x: f.minX, y: NSScreen.screens[0].frame.height - f.maxY, width: f.width, height: height)
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    if panel.frame != target { panel.setFrame(target, display: false) }
    let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    let rect = CGRect(x: 0, y: 0, width: f.width, height: height)
    if banner.frame != rect || last?.frame.height != f.height {
      banner.frame = rect
      backdrop.frame = rect
      vignette.frame = rect
      background.frame = rect
      openings.frame = rect
      // The native thumb grows to 32 pt while pressed. Keep the whole rail clear.
      let path = CGMutablePath()
      path.addRect(rect)
      path.addRoundedRect(
        in: CGRect(x: 8, y: 7, width: f.width - 16, height: 34),
        cornerWidth: 17, cornerHeight: 17)
      for x in [CGFloat(17), f.width - 20] {
        path.addEllipse(in: CGRect(x: x - 12, y: f.height - 32, width: 24, height: 24))
      }
      if f.height >= 114 {
        path.addRoundedRect(
          in: CGRect(x: rect.midX - 57, y: f.height - 72, width: 114, height: 20),
          cornerWidth: 10, cornerHeight: 10)
      }
      openings.path = path
      portrait.frame = CGRect(x: f.width - 120, y: height - 108, width: 108, height: 108)
      mask.frame = portrait.bounds
      title.frame = CGRect(x: 36, y: 96, width: f.width - 140, height: 24)
      model.frame = CGRect(x: 36, y: 74, width: f.width - 147, height: 18)
    }
    model.string = p.model + " ›"
    if last?.level != p.level {
      title.string = Pictures.titles[p.level]
      title.foregroundColor = colors[p.level]
      if last != nil && !reduced {
        let fade = CATransition()
        fade.type = .fade
        fade.duration = 0.2
        fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        backdrop.add(fade, forKey: "transition")
        portrait.add(fade, forKey: "transition")
      } else {
        backdrop.removeAllAnimations()
        portrait.removeAllAnimations()
      }
      portrait.contents = images[p.level].portrait
      backdrop.contents = images[p.level].backdrop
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

import Cocoa

struct Picker {
  let frame: CGRect
  let model: String
  let level: Int
  let thumb: CGFloat
  var step: CGFloat { (frame.width - 50) / 3 }
}

private func get(_ e: AXUIElement, _ key: String) -> CFTypeRef? {
  var v: CFTypeRef?
  AXUIElementCopyAttributeValue(e, key as CFString, &v)
  return v
}

private func bounds(_ e: AXUIElement) -> CGRect {
  var r = CGRect.zero
  if let v = get(e, "AXPosition"), CFGetTypeID(v) == AXValueGetTypeID() {
    AXValueGetValue(v as! AXValue, .cgPoint, &r.origin)
  }
  if let v = get(e, "AXSize"), CFGetTypeID(v) == AXValueGetTypeID() {
    AXValueGetValue(v as! AXValue, .cgSize, &r.size)
  }
  return r
}

final class Detector {
  let app: AXUIElement
  private var slider: AXUIElement?
  private var panel: AXUIElement?
  private var model = ""
  private var dragging = false
  private var lastLevel: Int?
  private var discovery = 0.0
  init(pid: pid_t) {
    app = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(app, 0.18)
    AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
  }
  private func findSlider(_ e: AXUIElement, depth: Int = 0) -> AXUIElement? {
    if get(e, "AXRole") as? String == "AXSlider" { return e }
    guard depth < 7, let children = get(e, "AXChildren") as? [AXUIElement], children.count <= 24
    else { return nil }
    for child in children.reversed() {
      if let result = findSlider(child, depth: depth + 1) { return result }
    }
    return nil
  }
  private func hit(_ x: CGFloat, _ y: CGFloat) -> AXUIElement? {
    var found: AXUIElement?
    AXUIElementCopyElementAtPosition(app, Float(x), Float(y), &found)
    return found
  }
  private func name(at frame: CGRect) -> String {
    var current = hit(frame.midX, frame.minY + 38)
    for _ in 0..<8 {
      guard let e = current else { break }
      for attr in ["AXValue", "AXTitle", "AXDescription"] {
        if let text = get(e, attr) as? String, text.hasPrefix("GPT-"), text.count < 70 {
          return text.components(separatedBy: CharacterSet(charactersIn: ",，\n")).first ?? text
        }
      }
      guard let parent = get(e, "AXParent") else { break }
      current = (parent as! AXUIElement)
    }
    return "模型"
  }
  private func attach(_ element: AXUIElement) -> Bool {
    var e = element
    var candidate: AXUIElement?
    for _ in 0..<10 {
      let f = bounds(e)
      if f.width > 440 || f.height > 200 { return false }
      let role = get(e, "AXRole") as? String
      if role == "AXSlider" { candidate = e }
      // Use the slider's own menu row. The model header is sometimes absent during a drag.
      if (210...320).contains(f.width), (22...26).contains(f.height), role == "AXMenuItem" {
        let frame = popup(f)
        let name = name(at: frame)
        let control = candidate ?? findSlider(e)
        if control != nil || name.hasPrefix("GPT-") || header(frame) != nil {
          slider = control
          panel = e
          model = name
          lastLevel = nil
          return true
        }
      }
      guard let parent = get(e, "AXParent") else { break }
      e = parent as! AXUIElement
    }
    return false
  }
  private func popup(_ track: CGRect) -> CGRect {
    CGRect(x: track.minX - 12, y: track.midY - 72, width: track.width + 24, height: 96)
  }
  private func discover() {
    if let focus = get(app, "AXFocusedUIElement"), attach(focus as! AXUIElement) { return }
    let m = NSEvent.mouseLocation
    var hit: AXUIElement?
    AXUIElementCopyElementAtPosition(
      app, Float(m.x), Float(NSScreen.screens[0].frame.height - m.y), &hit)
    if let hit { _ = attach(hit) }
  }
  private func header(_ f: CGRect) -> Int? {
    guard let label = hit(f.midX, f.minY + 20) else { return nil }
    let levels = [
      ["轻度", "低", "Low", "Light"], ["中", "Medium"], ["高", "High"],
      ["极高", "Extra high", "Extra High"],
    ]
    for key in ["AXValue", "AXTitle", "AXDescription"] {
      guard let value = get(label, key) as? String else { continue }
      let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
      if let i = levels.firstIndex(where: { $0.contains(text) }) { return i }
    }
    return nil
  }
  func read() -> Picker? {
    if panel == nil {
      let now = ProcessInfo.processInfo.systemUptime
      guard now >= discovery else { return nil }
      discovery = now + 0.075
      discover()
    }
    guard let panel else { return nil }
    let track = bounds(panel)
    guard track.width >= 210, track.height >= 20 else {
      self.panel = nil
      slider = nil
      dragging = false
      lastLevel = nil
      return nil
    }
    let f = popup(track)
    let span = track.width - 26
    let point = NSEvent.mouseLocation
    let mouse = CGPoint(x: point.x, y: NSScreen.screens[0].frame.height - point.y)
    dragging =
      NSEvent.pressedMouseButtons & 1 != 0
      && (dragging || track.insetBy(dx: -3, dy: -6).contains(mouse))
    var level: Int?
    var thumb: CGFloat?
    if dragging {
      let offset = min(span, max(0, mouse.x - f.minX - 25))
      level = Int((3 * offset / span).rounded())
      thumb = 25 + offset
    } else if let slider, let raw = get(slider, "AXValue") as? NSNumber, raw.doubleValue.isFinite {
      level = Int(min(3, max(0, raw.doubleValue)).rounded())
      let k = bounds(slider)
      if abs(k.midY - track.midY) < 5 && track.contains(k.center) { thumb = k.midX - f.minX }
    } else {
      level = header(f)
    }
    guard let n = level ?? lastLevel else { return nil }
    lastLevel = n
    return Picker(frame: f, model: model, level: n, thumb: thumb ?? 25 + CGFloat(n) * span / 3)
  }
}
extension CGRect {
  fileprivate var center: CGPoint { CGPoint(x: midX, y: midY) }
}

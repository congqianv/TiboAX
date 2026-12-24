import Cocoa

struct Picker: Equatable {
  let frame: CGRect
  let model: String
  let level: Int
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
  private var lastLevel: Int?
  private var container: AXUIElement?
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
          let name = text.components(separatedBy: CharacterSet(charactersIn: ",，\n")).first ?? text
          return name.replacingOccurrences(
            of: #"(?i)\s+(?:Ultra|Max|Extra High|High|Medium|Low|轻度|极高|高|中)\s*$"#, with: "",
            options: .regularExpression)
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
        let ancestor = popupContainer(e, track: f)
        let frame = Self.popup(f, container: ancestor.map(bounds))
        let name = name(at: frame)
        let control = candidate ?? findSlider(e)
        if control != nil || name.hasPrefix("GPT-") || header(frame) != nil
          || header(Self.popup(f, container: nil, expanded: true)) == 5
        {
          slider = control
          panel = e
          model = name
          container = ancestor
          lastLevel = nil
          return true
        }
      }
      guard let parent = get(e, "AXParent") else { break }
      e = parent as! AXUIElement
    }
    return false
  }
  // The track stays 24 points from the bottom while the header expands.
  static func popup(_ track: CGRect, container: CGRect?, expanded: Bool = false) -> CGRect {
    let bottom = track.midY + 24
    var height: CGFloat = expanded ? 120 : 96
    if let box = container, abs(box.width - track.width - 24) <= 2,
      abs(box.midX - track.midX) <= 2, abs(box.maxY - bottom) <= 2,
      (94...144).contains(box.height)
    {
      height = min(120, max(96, box.height.rounded()))
    }
    return CGRect(x: track.minX - 12, y: bottom - height, width: track.width + 24, height: height)
  }

  private func popupContainer(_ row: AXUIElement, track: CGRect) -> AXUIElement? {
    var node = row
    for _ in 0..<7 {
      guard let parent = get(node, "AXParent") else { break }
      node = parent as! AXUIElement
      let rect = bounds(node)
      if abs(rect.width - track.width - 24) <= 1, (94...144).contains(rect.height),
        abs(rect.maxY - track.midY - 24) <= 2
      {
        return node
      }
    }
    return nil
  }
  private func discover() {
    if let focus = get(app, "AXFocusedUIElement"), attach(focus as! AXUIElement) { return }
    let m = NSEvent.mouseLocation
    var hit: AXUIElement?
    AXUIElementCopyElementAtPosition(
      app, Float(m.x), Float(NSScreen.screens[0].frame.height - m.y), &hit)
    if let hit { _ = attach(hit) }
  }
  static func level(named title: String) -> Int? {
    let text = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    switch text {
    case "轻度", "低", "low", "light": return 0
    case "中", "medium": return 1
    case "高", "high": return 2
    case "极高", "extra high", "xhigh": return 3
    case "max": return 4
    case "ultra": return 5
    default: return nil
    }
  }

  private func header(_ f: CGRect) -> Int? {
    guard let label = hit(f.midX, f.minY + 20) else { return nil }
    for key in ["AXValue", "AXTitle", "AXDescription"] {
      if let value = get(label, key) as? String, let level = Self.level(named: value) {
        return level
      }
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
      container = nil
      discovery = 0
      return nil
    }
    // Use the native label first, even while AX reports a fractional slider value.
    let box = container.map(bounds)
    let f = Self.popup(track, container: box, expanded: lastLevel == 5)
    let alternate = Self.popup(track, container: nil, expanded: f.height < 108)
    let primary = header(f)
    let label = primary ?? header(alternate)
    var level = label
    if level == nil, let slider, let raw = get(slider, "AXValue") as? NSNumber {
      let value = raw.doubleValue
      if value.isFinite, value.rounded() == value, (0...5).contains(value) {
        level = Int(value)
      }
    }
    guard let selected = level ?? lastLevel else { return nil }
    lastLevel = selected
    let frame =
      primary == nil && label != nil
      ? alternate : Self.popup(track, container: box, expanded: selected == 5)
    if model == "模型" && label != nil { model = name(at: frame) }
    return Picker(frame: frame, model: model, level: selected)
  }
}

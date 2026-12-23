// EdgeSlide: slide one finger on a trackpad edge. Left = brightness, right = volume.
// Presses the real media keys, so macOS shows its own HUD.
import AppKit
import ApplicationServices
import ServiceManagement

// Every choice in the menu is saved here
let prefs = UserDefaults.standard
func setting(_ key: String) -> String { prefs.string(forKey: key) ?? "Off" }
var edge: Float { ["Narrow": 0.05, "Normal": 0.08, "Wide": 0.13][setting("width")] ?? 0.08 }
var stepSize: Float { ["Low": 0.05, "Normal": 0.025, "High": 0.015][setting("speed")] ?? 0.025 }

var zone: String?             // edge the finger is sliding on
var last: Float = 0
var cursor = CGPoint.zero
var began: Date?              // when the current touch started
var mostFingers = 0
var start = SIMD2<Float>(0, 0)
var moved: Float = 0

func mediaKey(_ key: Int) {
    for state in [0xA, 0xB] {   // key down, key up
        // Option+Shift gives the small quarter steps
        let flags = NSEvent.ModifierFlags(rawValue: UInt(state << 8))
            .union(key <= 3 ? [.option, .shift] : [])
        NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: flags,
                           timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                           data1: (key << 16) | (state << 8), data2: -1)?
            .cgEvent?.post(tap: .cghidEventTap)
    }
}

// Arrow keys: seeks in the video player that is in front
func arrowKey(_ code: CGKeyCode) {
    for down in [true, false] {
        CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)?.post(tap: .cghidEventTap)
    }
}

func shortcut(_ code: CGKeyCode, _ flags: CGEventFlags) {
    for down in [true, false] {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)
        event?.flags = flags
        event?.post(tap: .cghidEventTap)
    }
}

// MARK: Keyboard backlight (private CoreBrightness framework)
let keyboardLight: NSObject? = {
    _ = Bundle(path: "/System/Library/PrivateFrameworks/CoreBrightness.framework")?.load()
    return (NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type)?.init()
}()

func stepKeyboard(up: Bool) {
    typealias Get = @convention(c) (NSObject, Selector, UInt64) -> Float
    typealias Set = @convention(c) (NSObject, Selector, Float, UInt64) -> Bool
    let get = NSSelectorFromString("brightnessForKeyboard:")
    let set = NSSelectorFromString("setBrightness:forKeyboard:")
    let list = NSSelectorFromString("copyKeyboardBacklightIDs")
    guard let client = keyboardLight, client.responds(to: get), client.responds(to: set) else {
        print("Keyboard backlight control is not available"); return
    }
    var id: UInt64 = 1
    if client.responds(to: list),
       let ids = client.perform(list)?.takeRetainedValue() as? [NSNumber], let first = ids.first {
        id = first.uint64Value
    }
    let now = unsafeBitCast(client.method(for: get), to: Get.self)(client, get, id)
    let next = min(max(now + (up ? 0.0625 : -0.0625), 0), 1)
    _ = unsafeBitCast(client.method(for: set), to: Set.self)(client, set, next, id)
}

// Media key codes: volume 0/1, brightness 2/3, mute 7, play 16, next 17, previous 18
func run(_ action: String, up: Bool = true) {
    switch action {
    case "Volume": mediaKey(up ? 0 : 1)
    case "Brightness": mediaKey(up ? 2 : 3)
    case "Keyboard light": stepKeyboard(up: up)
    case "Screenshot": shortcut(23, [.maskCommand, .maskShift])
    case "Lock screen": shortcut(12, [.maskCommand, .maskControl])
    case "Spotlight": shortcut(49, .maskCommand)
    case "Mission Control":
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Mission Control.app"))
    case "Seek": arrowKey(up ? 124 : 123)
    case "Play / Pause": mediaKey(16)
    case "Mute": mediaKey(7)
    case "Next track": mediaKey(17)
    case "Previous track": mediaKey(18)
    default: return
    }
    buzz()
}

func handle(fingers: Int, x: Float, y: Float) {
    guard prefs.bool(forKey: "enabled") else { zone = nil; began = nil; return }

    if fingers == 0 {
        if let t = began, Date().timeIntervalSince(t) < 0.25 { tap() }
        began = nil; zone = nil
        return
    }
    if began == nil {                       // first finger just landed
        began = Date(); mostFingers = fingers; moved = 0
        start = SIMD2(x, y)
        cursor = CGEvent(source: nil)?.location ?? .zero
        if fingers == 1 {
            if x < edge { zone = "left"; last = y }
            else if x > 1 - edge { zone = "right"; last = y }
            else if y > 1 - edge { zone = "top"; last = x }
            else if y < edge { zone = "bottom"; last = x }
        }
        return
    }
    if fingers > mostFingers {              // another finger landed: measure from here
        mostFingers = fingers; start = SIMD2(x, y); moved = 0
    } else if fingers == mostFingers {
        moved = max(moved, max(abs(x - start.x), abs(y - start.y)))
    }
    if fingers > 1 { zone = nil; return }

    guard let z = zone, setting(z) != "Off" else { return }
    CGWarpMouseCursorPosition(cursor)       // keep the pointer still
    let now = (z == "left" || z == "right") ? y : x
    while abs(now - last) >= stepSize {
        let up = now > last
        run(setting(z), up: up)
        last += up ? stepSize : -stepSize
    }
}

func tap() {
    guard moved < 0.03 else { return }
    if mostFingers == 3 { run(setting("threeTap")); return }
    guard mostFingers == 1 else { return }
    let size: Float = 0.12                  // corner size
    let col = start.x < size ? "Left" : start.x > 1 - size ? "Right" : nil
    let row = start.y < size ? "bottom" : start.y > 1 - size ? "top" : nil
    if let c = col, let r = row { run(setting(r + c)) }
}

// MARK: Haptics (private actuator functions)
typealias GetID = @convention(c) (UnsafeMutableRawPointer, UnsafeMutablePointer<UInt64>) -> Int32
typealias MakeActuator = @convention(c) (UInt64) -> UnsafeMutableRawPointer?
typealias OpenActuator = @convention(c) (UnsafeMutableRawPointer) -> Int32
typealias Actuate = @convention(c) (UnsafeMutableRawPointer, Int32, UInt32, Float, Float) -> Int32
var actuators: [UnsafeMutableRawPointer] = []
var actuate: Actuate?

func buzz() {
    guard let strength = ["Light": 3, "Medium": 4, "Strong": 6][setting("haptic")] else { return }
    for a in actuators { _ = actuate?(a, Int32(strength), 0, 0, 0) }
}

// MARK: Raw trackpad touches (private MultitouchSupport framework)
typealias Callback = @convention(c) (UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, Int32, Double, Int32) -> Int32
typealias CreateList = @convention(c) () -> Unmanaged<CFArray>
typealias Register = @convention(c) (UnsafeMutableRawPointer, Callback) -> Void
typealias Start = @convention(c) (UnsafeMutableRawPointer, Int32) -> Void

let onTouch: Callback = { _, data, count, _, _ in
    var fingers = 0
    var x: Float = 0, y: Float = 0
    if let data = data {
        for i in 0..<Int(count) {
            let touch = data + i * 96                               // size of one touch record
            let state = touch.load(fromByteOffset: 20, as: Int32.self)
            if state == 3 || state == 4 {                           // finger is on the pad
                fingers += 1
                x += touch.load(fromByteOffset: 32, as: Float.self)
                y += touch.load(fromByteOffset: 36, as: Float.self)
            }
        }
    }
    if fingers > 1 { x /= Float(fingers); y /= Float(fingers) }
    DispatchQueue.main.async { handle(fingers: fingers, x: x, y: y) }
    return 0
}

var devices: CFArray?

func startTrackpad() {
    let path = "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"
    guard let lib = dlopen(path, RTLD_NOW),
          let a = dlsym(lib, "MTDeviceCreateList"),
          let b = dlsym(lib, "MTRegisterContactFrameCallback"),
          let c = dlsym(lib, "MTDeviceStart") else { fatalError("MultitouchSupport unavailable") }
    let list = unsafeBitCast(a, to: CreateList.self)().takeRetainedValue()
    devices = list
    for i in 0..<CFArrayGetCount(list) {
        let device = UnsafeMutableRawPointer(mutating: CFArrayGetValueAtIndex(list, i)!)
        unsafeBitCast(b, to: Register.self)(device, onTouch)
        unsafeBitCast(c, to: Start.self)(device, 0)

        if let g = dlsym(lib, "MTDeviceGetDeviceID"), let m = dlsym(lib, "MTActuatorCreateFromDeviceID"),
           let o = dlsym(lib, "MTActuatorOpen"), let p = dlsym(lib, "MTActuatorActuate") {
            var id: UInt64 = 0
            _ = unsafeBitCast(g, to: GetID.self)(device, &id)
            if let act = unsafeBitCast(m, to: MakeActuator.self)(id),
               unsafeBitCast(o, to: OpenActuator.self)(act) == 0 {
                actuators.append(act)
                actuate = unsafeBitCast(p, to: Actuate.self)
            }
        }
    }
}

// MARK: Menu bar
class AppDelegate: NSObject, NSApplicationDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

    func applicationDidFinishLaunching(_ note: Notification) {
        // Needed to press keys: asks for Accessibility permission
        _ = AXIsProcessTrustedWithOptions(
            [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        prefs.register(defaults: [
            "enabled": true, "left": "Brightness", "right": "Volume", "top": "Seek", "bottom": "Keyboard light",
            "topLeft": "Screenshot", "topRight": "Mute", "bottomLeft": "Play / Pause", "bottomRight": "Next track",
            "threeTap": "Mute", "haptic": "Medium", "width": "Normal", "speed": "Normal"])
        item.button?.title = "◧"
        buildMenu()
        startTrackpad()
    }

    func buildMenu() {
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "EdgeSlide v4", action: nil, keyEquivalent: ""))
        let login = NSMenuItem(title: "Start at login", action: #selector(toggleLogin), keyEquivalent: "")
        login.target = self
        login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        menu.addItem(login)
        let on = NSMenuItem(title: "Enabled", action: #selector(toggle), keyEquivalent: "")
        on.state = prefs.bool(forKey: "enabled") ? .on : .off
        on.target = self
        menu.addItem(on)

        let slides = ["Off", "Volume", "Brightness", "Keyboard light", "Seek"]
        let taps = ["Off", "Play / Pause", "Mute", "Next track", "Previous track",
                    "Screenshot", "Lock screen", "Spotlight", "Mission Control"]
        let rows: [(String, String, [String])] = [
            ("Left edge", "left", slides), ("Right edge", "right", slides),
            ("Top edge", "top", slides), ("Bottom edge", "bottom", slides),
            ("Top-left tap", "topLeft", taps), ("Top-right tap", "topRight", taps),
            ("Bottom-left tap", "bottomLeft", taps), ("Bottom-right tap", "bottomRight", taps),
            ("Three-finger tap", "threeTap", taps),
            ("Haptic feedback", "haptic", ["Off", "Light", "Medium", "Strong"]),
            ("Edge width", "width", ["Narrow", "Normal", "Wide"]),
            ("Sensitivity", "speed", ["Low", "Normal", "High"])]
        for (title, key, options) in rows {
            let parent = NSMenuItem(title: "\(title): \(setting(key))", action: nil, keyEquivalent: "")
            let sub = NSMenu()
            for option in options {
                let entry = NSMenuItem(title: option, action: #selector(choose), keyEquivalent: "")
                entry.target = self
                entry.representedObject = [key, option]
                entry.state = setting(key) == option ? .on : .off
                sub.addItem(entry)
            }
            parent.submenu = sub
            menu.addItem(parent)
        }
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        item.menu = menu
    }

    @objc func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch { print("Start at login failed: \(error)") }
        buildMenu()
    }
    @objc func toggle() { prefs.set(!prefs.bool(forKey: "enabled"), forKey: "enabled"); buildMenu() }
    @objc func choose(_ sender: NSMenuItem) {
        guard let pair = sender.representedObject as? [String] else { return }
        prefs.set(pair[1], forKey: pair[0])
        buildMenu()
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()

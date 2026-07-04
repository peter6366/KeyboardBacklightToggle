import AppKit
import Foundation
import ObjectiveC.runtime

// MARK: - Private CoreBrightness bridge
//
// macOS keyboard backlight is controlled internally through the private
// CoreBrightness.framework, class `KeyboardBrightnessClient`. This is the
// same framework System Settings and the F5/F6 keys use behind the scenes.
// There is no public/documented API for this, so we bind to it dynamically
// at runtime instead of linking against a private header.
//
// We call the methods via their raw IMP (function pointer) rather than
// casting the instance to a Swift @objc protocol, since a private Apple
// class won't formally declare conformance to a protocol we made up.
//
// Real Objective-C type encodings (discovered via method_getTypeEncoding):
//   setBrightness:forKeyboard:   -> B28@0:8f16Q20   (returns BOOL, keyboard ID is UInt64)
//   brightnessForKeyboard:       -> f24@0:8Q16       (keyboard ID is UInt64)
//   copyKeyboardBacklightIDs     -> @16@0:8          (returns NSArray<NSNumber*>, +1 retained)
//   isKeyboardBuiltIn:           -> B24@0:8Q16

private let setBrightnessSelector = Selector(("setBrightness:forKeyboard:"))
private let getBrightnessSelector = Selector(("brightnessForKeyboard:"))
private let copyIDsSelector = Selector(("copyKeyboardBacklightIDs"))
private let isBuiltInSelector = Selector(("isKeyboardBuiltIn:"))

private typealias SetBrightnessFn = @convention(c) (AnyObject, Selector, Float, UInt64) -> Bool
private typealias GetBrightnessFn = @convention(c) (AnyObject, Selector, UInt64) -> Float
private typealias CopyIDsFn = @convention(c) (AnyObject, Selector) -> Unmanaged<AnyObject>?
private typealias IsBuiltInFn = @convention(c) (AnyObject, Selector, UInt64) -> Bool

final class KeyboardBacklight {

    static let shared = KeyboardBacklight()

    private var instance: NSObject?
    private var setFn: SetBrightnessFn?
    private var getFn: GetBrightnessFn?
    private var keyboardId: UInt64 = 0

    /// Human-readable reason initialization failed, shown once if it happens.
    private(set) var lastError: String = ""

    private init() {
        let path = "/System/Library/PrivateFrameworks/CoreBrightness.framework"
        guard let bundle = Bundle(path: path), bundle.load() else {
            lastError = "Nepodařilo se načíst CoreBrightness.framework."
            return
        }
        guard let cls = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else {
            lastError = "Třída KeyboardBrightnessClient nebyla nalezena (rozhraní se pravděpodobně v této verzi macOS změnilo)."
            return
        }
        let obj = cls.init()
        guard let setMethod = class_getInstanceMethod(cls, setBrightnessSelector),
              let getMethod = class_getInstanceMethod(cls, getBrightnessSelector) else {
            lastError = "Metody pro řízení podsvícení nebyly nalezeny."
            return
        }
        self.setFn = unsafeBitCast(method_getImplementation(setMethod), to: SetBrightnessFn.self)
        self.getFn = unsafeBitCast(method_getImplementation(getMethod), to: GetBrightnessFn.self)
        self.instance = obj

        // Discover the real keyboard backlight device ID — it is not 0.
        var discoveredIDs: [UInt64] = []
        if let copyIDsMethod = class_getInstanceMethod(cls, copyIDsSelector) {
            let copyIDsFn = unsafeBitCast(method_getImplementation(copyIDsMethod), to: CopyIDsFn.self)
            if let unmanaged = copyIDsFn(obj, copyIDsSelector) {
                let idsObject = unmanaged.takeRetainedValue()
                if let idsArray = idsObject as? [NSNumber] {
                    discoveredIDs = idsArray.map { $0.uint64Value }
                }
            }
        }

        if discoveredIDs.isEmpty {
            lastError = "Nepodařilo se zjistit ID podsvícení klávesnice."
        } else if discoveredIDs.count == 1 {
            keyboardId = discoveredIDs[0]
        } else if let builtInMethod = class_getInstanceMethod(cls, isBuiltInSelector) {
            let isBuiltInFn = unsafeBitCast(method_getImplementation(builtInMethod), to: IsBuiltInFn.self)
            keyboardId = discoveredIDs.first(where: { isBuiltInFn(obj, isBuiltInSelector, $0) }) ?? discoveredIDs[0]
        } else {
            keyboardId = discoveredIDs[0]
        }
    }

    var isAvailable: Bool { instance != nil && setFn != nil && getFn != nil }

    /// Current brightness, 0.0...1.0
    func currentBrightness() -> Float {
        guard let instance, let getFn else { return 0 }
        return getFn(instance, getBrightnessSelector, keyboardId)
    }

    @discardableResult
    func setBrightness(_ value: Float) -> Bool {
        guard let instance, let setFn else { return false }
        return setFn(instance, setBrightnessSelector, max(0, min(1, value)), keyboardId)
    }
}

// MARK: - Menu bar app

final class AppDelegate: NSObject, NSApplicationDelegate {

    private var statusItem: NSStatusItem!
    private var lastOnBrightness: Float = 0.5
    private let defaultsKey = "LastOnBrightness"

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Restore last remembered "on" level between launches.
        let saved = UserDefaults.standard.float(forKey: defaultsKey)
        if saved > 0 {
            lastOnBrightness = saved
        }

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        updateIcon()

        let menu = NSMenu()

        let onItem = NSMenuItem(title: "Zapnout podsvícení", action: #selector(turnOn), keyEquivalent: "")
        onItem.target = self
        menu.addItem(onItem)

        let offItem = NSMenuItem(title: "Vypnout podsvícení", action: #selector(turnOff), keyEquivalent: "")
        offItem.target = self
        menu.addItem(offItem)

        menu.addItem(NSMenuItem.separator())

        // Manual brightness presets — no ambient-light automation, no
        // inactivity timeout, purely user-triggered.
        for pct in [25, 50, 75, 100] {
            let item = NSMenuItem(title: "Nastavit na \(pct) %", action: #selector(setPreset(_:)), keyEquivalent: "")
            item.target = self
            item.tag = pct
            menu.addItem(item)
        }

        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Ukončit", action: #selector(quit), keyEquivalent: "q"))

        statusItem.menu = menu

        if !KeyboardBacklight.shared.isAvailable {
            let alert = NSAlert()
            alert.messageText = "Nepodařilo se připojit k podsvícení klávesnice"
            alert.informativeText = KeyboardBacklight.shared.lastError
            alert.runModal()
        }
    }

    private func updateIcon() {
        let current = KeyboardBacklight.shared.currentBrightness()
        let symbolName = current > 0 ? "keyboard.fill" : "keyboard"
        statusItem.button?.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "Podsvícení klávesnice")
    }

    @objc private func turnOn() {
        KeyboardBacklight.shared.setBrightness(lastOnBrightness)
        updateIcon()
    }

    @objc private func turnOff() {
        let current = KeyboardBacklight.shared.currentBrightness()
        if current > 0 {
            lastOnBrightness = current
            UserDefaults.standard.set(lastOnBrightness, forKey: defaultsKey)
        }
        KeyboardBacklight.shared.setBrightness(0)
        updateIcon()
    }

    @objc private func setPreset(_ sender: NSMenuItem) {
        let value = Float(sender.tag) / 100.0
        lastOnBrightness = value
        UserDefaults.standard.set(value, forKey: defaultsKey)
        KeyboardBacklight.shared.setBrightness(value)
        updateIcon()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory) // menu-bar-only, no Dock icon
app.run()

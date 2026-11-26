import AppKit
import ApplicationServices
import QuartzCore
import ServiceManagement
import os

// MARK: - Settings

enum Prefs {
    static let d = UserDefaults.standard
    static var enabled: Bool {
        get { d.object(forKey: "enabled") as? Bool ?? true }
        set { d.set(newValue, forKey: "enabled") }
    }
    static var reversed: Bool {
        get { d.bool(forKey: "reversed") }
        set { d.set(newValue, forKey: "reversed") }
    }
    static var tau: Double {
        get { d.object(forKey: "smoothTime") as? Double ?? 0.16 }
        set { d.set(newValue, forKey: "smoothTime") }
    }
    static var speed: Double {
        get { d.object(forKey: "speed") as? Double ?? 1.0 }
        set { d.set(newValue, forKey: "speed") }
    }
}

// MARK: - Globals used by the C event-tap callback

private let marker: Int64 = 0x474C4944 // "GLID" — tags our own synthetic events
private var engine = SmoothEngine()
private var tapPort: CFMachPort?
private var lastFlags = CGEventFlags()
private var wake: (() -> Void)?

private let tapCallback: CGEventTapCallBack = { _, type, event, _ in
    if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
        if let p = tapPort { CGEvent.tapEnable(tap: p, enable: true) }
        return Unmanaged.passUnretained(event)
    }
    guard type == .scrollWheel, Prefs.enabled else { return Unmanaged.passUnretained(event) }
    // Trackpad / Magic Mouse already smooth; our own output must not loop.
    if event.getIntegerValueField(.scrollWheelEventIsContinuous) != 0 ||
        event.getIntegerValueField(.eventSourceUserData) == marker {
        return Unmanaged.passUnretained(event)
    }
    func lines(_ fixed: CGEventField, _ whole: CGEventField) -> Double {
        let f = event.getDoubleValueField(fixed)
        return f != 0 ? f : Double(event.getIntegerValueField(whole))
    }
    let y = lines(.scrollWheelEventFixedPtDeltaAxis1, .scrollWheelEventDeltaAxis1)
    let x = lines(.scrollWheelEventFixedPtDeltaAxis2, .scrollWheelEventDeltaAxis2)
    if y == 0 && x == 0 { return Unmanaged.passUnretained(event) }
    let s = Prefs.reversed ? -1.0 : 1.0
    lastFlags = event.flags
    engine.add(linesY: y * s, linesX: x * s)
    wake?()
    return nil // swallow the coarse tick
}

// MARK: - App

final class App: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let log = Logger(subsystem: "io.github.fiyxxx.glide-mouse", category: "app")
    private var item: NSStatusItem!
    private var link: CADisplayLink?
    private var lastTS: CFTimeInterval = 0
    private var trustTimer: Timer?

    private var statusItem: NSMenuItem!
    private var toggleItem: NSMenuItem!
    private var reverseItem: NSMenuItem!
    private var loginItem: NSMenuItem!
    private var smoothItems: [(NSMenuItem, Double)] = []
    private var speedItems: [(NSMenuItem, Double)] = []

    func applicationDidFinishLaunching(_ n: Notification) {
        applyPrefs()
        buildMenu()
        wake = { [weak self] in self?.startLink() }
        if !AXIsProcessTrusted() {
            _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        }
        installTap()
        if tapPort == nil {
            log.notice("waiting for Accessibility permission")
            trustTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] t in
                guard let self else { return }
                self.installTap()
                if tapPort != nil { t.invalidate(); self.trustTimer = nil }
            }
        }
        if UserDefaults.standard.object(forKey: "firstRun") == nil {
            UserDefaults.standard.set(false, forKey: "firstRun")
            try? SMAppService.mainApp.register()
        }
    }

    // MARK: Tap

    private func installTap() {
        guard tapPort == nil else { return }
        let mask = CGEventMask(1 << CGEventType.scrollWheel.rawValue)
        guard let p = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
                                        options: .defaultTap, eventsOfInterest: mask,
                                        callback: tapCallback, userInfo: nil) else { return }
        tapPort = p
        let src = CFMachPortCreateRunLoopSource(nil, p, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
        CGEvent.tapEnable(tap: p, enable: true)
        log.notice("event tap installed")
        refresh()
    }

    // MARK: Frame pump (exists only while a glide is in flight)

    private func startLink() {
        guard link == nil, let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let l = screen.displayLink(target: self, selector: #selector(tick(_:)))
        l.add(to: .main, forMode: .common)
        link = l
        lastTS = 0
    }

    private func stopLink() {
        link?.invalidate()
        link = nil
    }

    @objc private func tick(_ l: CADisplayLink) {
        var dt = lastTS == 0 ? l.targetTimestamp - l.timestamp : l.timestamp - lastTS
        lastTS = l.timestamp
        dt = min(max(dt, 0.001), 0.05)
        let d = engine.frame(dt: dt)
        if d.any, let e = CGEvent(scrollWheelEvent2Source: nil, units: .pixel,
                                  wheelCount: 2, wheel1: d.yInt, wheel2: d.xInt, wheel3: 0) {
            e.setIntegerValueField(.scrollWheelEventIsContinuous, value: 1)
            e.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: d.yFrac)
            e.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis2, value: d.xFrac)
            e.setIntegerValueField(.eventSourceUserData, value: marker)
            e.flags = lastFlags
            if let loc = CGEvent(source: nil)?.location { e.location = loc }
            e.post(tap: .cgSessionEventTap)
        }
        if !engine.isActive { stopLink() }
    }

    // MARK: Menu

    private func applyPrefs() {
        engine.smoothTime = Prefs.tau
        engine.step = 40 * Prefs.speed
    }

    private func buildMenu() {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let img = NSImage(systemSymbolName: "computermouse", accessibilityDescription: "Glide-Mouse")
        img?.isTemplate = true
        item.button?.image = img

        let m = NSMenu()
        m.delegate = self
        m.autoenablesItems = false

        statusItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        statusItem.isEnabled = false
        m.addItem(statusItem)
        m.addItem(.separator())

        toggleItem = NSMenuItem(title: "Smooth Scrolling", action: #selector(toggle), keyEquivalent: "")
        toggleItem.target = self
        m.addItem(toggleItem)

        let smooth = NSMenu()
        for (name, v) in [("Snappy", 0.10), ("Balanced", 0.16), ("Silky", 0.26)] {
            let i = NSMenuItem(title: name, action: #selector(setSmooth(_:)), keyEquivalent: "")
            i.target = self; i.representedObject = v
            smooth.addItem(i); smoothItems.append((i, v))
        }
        let smoothParent = NSMenuItem(title: "Smoothness", action: nil, keyEquivalent: "")
        smoothParent.submenu = smooth
        m.addItem(smoothParent)

        let speed = NSMenu()
        for v in [0.5, 1.0, 1.5, 2.0, 3.0] {
            let i = NSMenuItem(title: "\(v == v.rounded() ? String(Int(v)) : String(v))×",
                               action: #selector(setSpeed(_:)), keyEquivalent: "")
            i.target = self; i.representedObject = v
            speed.addItem(i); speedItems.append((i, v))
        }
        let speedParent = NSMenuItem(title: "Speed", action: nil, keyEquivalent: "")
        speedParent.submenu = speed
        m.addItem(speedParent)

        reverseItem = NSMenuItem(title: "Reverse Direction", action: #selector(toggleReverse), keyEquivalent: "")
        reverseItem.target = self
        m.addItem(reverseItem)

        m.addItem(.separator())
        loginItem = NSMenuItem(title: "Launch at Login", action: #selector(toggleLogin), keyEquivalent: "")
        loginItem.target = self
        m.addItem(loginItem)
        let quit = NSMenuItem(title: "Quit Glide-Mouse", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        m.addItem(quit)

        item.menu = m
        refresh()
    }

    func menuNeedsUpdate(_ menu: NSMenu) { refresh() }

    private func refresh() {
        statusItem.title = tapPort == nil ? "Grant Accessibility access to start…"
                         : Prefs.enabled ? "Active" : "Paused"
        toggleItem.state = Prefs.enabled ? .on : .off
        reverseItem.state = Prefs.reversed ? .on : .off
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
        for (i, v) in smoothItems { i.state = abs(v - Prefs.tau) < 0.001 ? .on : .off }
        for (i, v) in speedItems { i.state = abs(v - Prefs.speed) < 0.001 ? .on : .off }
        item.button?.appearsDisabled = !Prefs.enabled || tapPort == nil
    }

    @objc private func toggle() { Prefs.enabled.toggle(); refresh() }
    @objc private func toggleReverse() { Prefs.reversed.toggle(); refresh() }
    @objc private func setSmooth(_ s: NSMenuItem) { Prefs.tau = s.representedObject as! Double; applyPrefs(); refresh() }
    @objc private func setSpeed(_ s: NSMenuItem) { Prefs.speed = s.representedObject as! Double; applyPrefs(); refresh() }
    @objc private func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch { log.error("login item: \(error.localizedDescription)") }
        refresh()
    }
}

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()

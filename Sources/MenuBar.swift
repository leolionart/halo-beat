import AppKit

func runMenuBarApp() -> Never {
    let app = NSApplication.shared, delegate = MenuBar()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) { app.run() }
    exit(0)
}

/// Màn hình có vòng sáng: đèn chạy thì vòng hiện, tắt thì chỉ còn màn hình.
func statusIcon(on: Bool) -> NSImage {
    let image = NSImage(size: NSSize(width: 20, height: 18), flipped: false) { _ in
        NSColor.black.set()
        let screen = NSBezierPath(roundedRect: NSRect(x: 5, y: 5.5, width: 10, height: 7), xRadius: 1.5, yRadius: 1.5)
        if on {
            screen.fill()
            let ring = NSBezierPath(roundedRect: NSRect(x: 2, y: 2.5, width: 16, height: 13), xRadius: 4, yRadius: 4)
            ring.lineWidth = 1.5; ring.stroke()
        } else { screen.lineWidth = 1.5; screen.stroke() }
        return true
    }
    image.isTemplate = true
    return image
}

/// Không dùng DispatchQueue.main: lúc chờ thoát, hàng đợi đó có thể đang bị chính lệnh thoát chiếm.
private func onMain(_ work: @escaping () -> Void) {
    RunLoop.main.perform(inModes: [.common, .modalPanel], block: work)
    CFRunLoopWakeUp(CFRunLoopGetMain())
}

private final class MenuBar: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let defaults = UserDefaults.standard
    private var engine: Engine?, message: String?, needsPermission = false
    private var asleep = false, quitting = false, signals: [DispatchSourceSignal] = []
    private let slider = NSSlider(value: 8, minValue: 2, maxValue: 10, target: nil, action: nil)
    private let sliderLabel = NSTextField(labelWithString: "")
    private lazy var sliderView = makeSliderView()

    private var on: Bool { get { defaults.bool(forKey: "on") } set { defaults.set(newValue, forKey: "on") } }
    private var mode: Mode {
        get { Mode(rawValue: defaults.string(forKey: "mode") ?? "") ?? .screen }
        set { defaults.set(newValue.rawValue, forKey: "mode"); engine?.mode = newValue }
    }
    private var cap: Int {
        get { defaults.object(forKey: "max") == nil ? 8 : min(10, max(2, defaults.integer(forKey: "max"))) }
        set { defaults.set(newValue, forKey: "max"); engine?.cap = newValue }
    }

    private var drift: Bool {
        get { defaults.object(forKey: "drift") == nil || defaults.bool(forKey: "drift") }
        set { defaults.set(newValue, forKey: "drift"); engine?.drift = newValue }
    }

    func applicationDidFinishLaunching(_ n: Notification) {
        let menu = NSMenu(); menu.delegate = self; menu.autoenablesItems = false
        item.menu = menu
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(self, selector: #selector(sleep), name: NSWorkspace.screensDidSleepNotification, object: nil)
        ws.addObserver(self, selector: #selector(wake), name: NSWorkspace.screensDidWakeNotification, object: nil)
        for s in [SIGINT, SIGTERM, SIGHUP] {
            signal(s, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: s, queue: .main)
            source.setEventHandler { onMain { NSApp.terminate(nil) } }
            source.resume(); signals.append(source)
        }
        if on { start() }
        refresh()
    }
    /// Mở app lần nữa từ Finder thì bung menu, để thấy app đang nằm ở đâu.
    func applicationShouldHandleReopen(_ a: NSApplication, hasVisibleWindows: Bool) -> Bool {
        DispatchQueue.main.async { self.item.button?.performClick(nil) }
        return false
    }
    func applicationShouldTerminate(_ a: NSApplication) -> NSApplication.TerminateReply {
        guard let e = engine else { return .terminateNow }
        quitting = true; e.stop()
        return .terminateLater
    }

    private func start() {
        guard engine == nil, !asleep else { return }
        message = nil; needsPermission = false
        let e = Engine(mode: mode, cap: cap)
        e.drift = drift
        engine = e
        e.onSilence = { [weak self] silent in
            DispatchQueue.main.async {
                guard let self, self.engine === e, self.mode == .beat else { return }
                self.message = silent ? "Chưa nghe thấy nhạc" : nil; self.needsPermission = silent
            }
        }
        DispatchQueue.global(qos: .userInitiated).async {
            var failure: String?
            do { try e.run() } catch { failure = "\(error)" }
            onMain { self.finished(failure) }
        }
    }
    private func finished(_ failure: String?) {
        engine = nil
        if quitting { NSApp.reply(toApplicationShouldTerminate: true); return }
        if asleep { return } // thức dậy sẽ chạy lại
        if let failure {
            on = false; message = failure
            needsPermission = mode == .screen && !CGPreflightScreenCaptureAccess()
        } else if on { start() }
        refresh()
    }
    @objc private func sleep() { asleep = true; engine?.stop(fast: true) }
    @objc private func wake() {
        // Màn cần vài giây mới nhận lệnh DDC sau khi thức.
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { self.asleep = false; if self.on { self.start() }; self.refresh() }
    }

    private func refresh() {
        item.button?.image = statusIcon(on: on)
        item.button?.setAccessibilityLabel(on ? "HaloBeat đang bật" : "HaloBeat đang tắt")
        item.button?.toolTip = "HaloBeat"
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        func add(_ title: String, _ symbol: String, _ action: Selector?, checked: Bool = false, key: String = "") {
            let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
            i.target = self; i.state = checked ? .on : .off; i.isEnabled = action != nil
            i.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            menu.addItem(i)
        }
        add(on ? "Tắt đèn" : "Bật đèn", on ? "lightbulb.slash" : "lightbulb", #selector(toggle))
        if let message { add(message, "exclamationmark.triangle", nil) }
        if needsPermission { add("Mở cài đặt quyền…", "gearshape", #selector(openPermissions)) }
        menu.addItem(.separator())
        add("Theo màn hình", "display", #selector(useScreen), checked: mode == .screen)
        add("Theo nhạc", "music.note", #selector(useBeat), checked: mode == .beat)
        menu.addItem(.separator())
        add("Tự chuyển màu vàng – trắng", "paintpalette", #selector(toggleDrift), checked: drift)
        let s = NSMenuItem(); s.view = sliderView; menu.addItem(s)
        slider.integerValue = cap; showCap()
        menu.addItem(.separator())
        add("Thoát HaloBeat", "rectangle.portrait.and.arrow.right", #selector(quit), key: "q")
    }

    private func makeSliderView() -> NSView {
        let v = NSView(frame: NSRect(x: 0, y: 0, width: 240, height: 50))
        let sun = NSImageView(frame: NSRect(x: 14, y: 28, width: 18, height: 17))
        sun.image = NSImage(systemSymbolName: "sun.max", accessibilityDescription: nil)
        v.addSubview(sun)
        sliderLabel.frame = NSRect(x: 38, y: 28, width: 188, height: 17)
        sliderLabel.font = .menuFont(ofSize: 0)
        slider.frame = NSRect(x: 14, y: 4, width: 212, height: 22)
        slider.numberOfTickMarks = 9; slider.allowsTickMarkValuesOnly = true
        slider.isContinuous = true; slider.target = self; slider.action = #selector(slide)
        slider.setAccessibilityLabel("Độ sáng tối đa")
        v.addSubview(sliderLabel); v.addSubview(slider)
        return v
    }
    private func showCap() { sliderLabel.stringValue = "Độ sáng tối đa: \(cap)/10" }

    @objc private func toggle() {
        on.toggle(); message = nil; needsPermission = false
        if on { start() } else { engine?.stop() }
        refresh()
    }
    @objc private func useScreen() { pick(.screen) }
    @objc private func useBeat() { pick(.beat) }
    private func pick(_ m: Mode) { message = nil; needsPermission = false; mode = m }
    @objc private func toggleDrift() { drift.toggle() }
    @objc private func slide() { if slider.integerValue != cap { cap = slider.integerValue; showCap() } }
    @objc private func openPermissions() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
    }
    @objc private func quit() { NSApp.terminate(nil) }
}

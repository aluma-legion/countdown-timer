// A frameless desktop window around index.html.
import AppKit
import ServiceManagement
import WebKit

let margin: CGFloat = 16        // room around the dial for its shadow
let sizes: [(name: String, points: CGFloat)] = [("Small", 180), ("Medium", 260), ("Large", 380)]

// The page's own layout is for a full browser window; these rules fit it to the widget.
let widgetCSS = """
html, body { overflow: hidden; background: transparent !important; }
body { display: block !important; padding: \(Int(margin))px !important; --size: calc(100vw - \(Int(margin * 2))px) !important; }
.timer { box-shadow: 0 3px 12px rgb(0 0 0 / .22); cursor: move; }
.mute { display: none !important; }
"""

// The page owns the sound setting; this tells the menu what it is.
let soundReporter = """
{
  const report = () => webkit.messageHandlers.sound.postMessage(soundEnabled);
  document.getElementById('sound').addEventListener('click', report);
  report();
}
"""

final class WidgetWindow: NSWindow {
    override var canBecomeKey: Bool { true }    // frameless windows refuse the keyboard by default
    override var canBecomeMain: Bool { true }

    // macOS holds windows below the menu bar, which blocks the way to a display above.
    var isDragging = false
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        isDragging ? frameRect : super.constrainFrameRect(frameRect, to: screen)
    }
}

final class DialView: WKWebView {
    // Twist right away, without a first click to focus the app.
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // The round dial is for twisting; the case around it moves the window.
    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { return rightMouseDown(with: event) }
        let p = convert(event.locationInWindow, from: nil)
        let y = isFlipped ? p.y : bounds.height - p.y
        let size = bounds.width - margin * 2
        let fromCenter = hypot(p.x - bounds.midX, y - margin - size / 2)
        let onCase = y < margin + size && fromCenter > size * 0.46
        if onCase { dragWindow() } else { super.mouseDown(with: event) }
    }

    // Moves the window by hand, since performDrag stops at the menu bar.
    private func dragWindow() {
        guard let window = window as? WidgetWindow else { return }
        window.isDragging = true
        defer { window.isDragging = false }
        let start = NSEvent.mouseLocation, origin = window.frame.origin
        window.trackEvents(matching: [.leftMouseDragged, .leftMouseUp], timeout: NSEvent.foreverDuration,
                           mode: .eventTracking) { event, stop in
            let mouse = NSEvent.mouseLocation
            window.setFrameOrigin(NSPoint(x: origin.x + mouse.x - start.x, y: origin.y + mouse.y - start.y))
            if event?.type == .leftMouseUp { stop.pointee = true }
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        if let menu { NSMenu.popUpContextMenu(menu, with: event, for: self) }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, WKScriptMessageHandler {
    private var window: WidgetWindow!
    private var web: DialView!
    private var activity: NSObjectProtocol?
    private var soundEnabled = true
    private let defaults = UserDefaults.standard

    func applicationDidFinishLaunching(_ notification: Notification) {
        defaults.register(defaults: ["floats": true, "size": 260.0])

        let config = WKWebViewConfiguration()
        config.preferences.inactiveSchedulingPolicy = .none     // keep counting while covered
        config.mediaTypesRequiringUserActionForPlayback = []
        config.userContentController.add(self, name: "running")
        config.userContentController.add(self, name: "sound")
        config.userContentController.addUserScript(WKUserScript(
            source: "document.head.append(Object.assign(document.createElement('style'), { textContent: `\(widgetCSS)` }))",
            injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        config.userContentController.addUserScript(WKUserScript(
            source: soundReporter, injectionTime: .atDocumentEnd, forMainFrameOnly: true))

        window = WidgetWindow(contentRect: NSRect(origin: .zero, size: windowSize()),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.title = "Countdown Timer"
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false

        web = DialView(frame: .zero, configuration: config)
        web.setValue(false, forKey: "drawsBackground")
        web.menu = optionsMenu()
        window.contentView = web

        let page = Bundle.main.url(forResource: "index", withExtension: "html")!
        web.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())

        window.center()
        window.setFrameAutosaveName("dial")
        resize()
        applyLevel()
        NSApp.mainMenu = mainMenu()
        window.makeKeyAndOrderFront(nil)
    }

    func applicationShouldHandleReopen(_ app: NSApplication, hasVisibleWindows: Bool) -> Bool {
        window.makeKeyAndOrderFront(nil)
        return false
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        let on = message.body as? Bool ?? false
        if message.name == "sound" { soundEnabled = on } else { keepAwake(on) }
    }

    // While counting, keep the Mac and its display awake so the dial shows and the chime is on time.
    private func keepAwake(_ running: Bool) {
        if running, activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(
                options: [.userInitiated, .idleDisplaySleepDisabled], reason: "Timer running")
        } else if !running, let current = activity {
            ProcessInfo.processInfo.endActivity(current)
            activity = nil
        }
    }

    // MARK: Window

    private func windowSize() -> NSSize {
        let size = defaults.double(forKey: "size") + margin * 2
        return NSSize(width: size, height: size)
    }

    private func resize() {
        let size = windowSize()
        var frame = NSRect(x: window.frame.midX - size.width / 2, y: window.frame.maxY - size.height,
                           width: size.width, height: size.height)
        if let screen = (window.screen ?? NSScreen.main)?.visibleFrame {
            frame.origin.x = max(screen.minX, min(frame.minX, screen.maxX - frame.width))
            frame.origin.y = max(screen.minY, min(frame.minY, screen.maxY - frame.height))
        }
        window.setFrame(frame, display: true)
    }

    private func applyLevel() {
        if defaults.bool(forKey: "floats") {
            window.level = .floating
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        } else {
            // Just above the desktop icons, so it can still be clicked.
            window.level = NSWindow.Level(Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
            window.collectionBehavior = [.canJoinAllSpaces, .stationary]
        }
    }

    // MARK: Menus

    private func optionsMenu() -> NSMenu {
        let menu = NSMenu(title: "Timer")
        menu.delegate = self
        menu.addItem(item("Float Above Other Windows", #selector(toggleFloat)))
        menu.addItem(item("Sound", #selector(toggleSound)))
        menu.addItem(.separator())
        for size in sizes {
            let entry = item(size.name, #selector(pickSize))
            entry.representedObject = Double(size.points)
            menu.addItem(entry)
        }
        menu.addItem(.separator())
        menu.addItem(item("Open at Login", #selector(toggleLogin)))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Quit Countdown Timer", action: #selector(NSApplication.terminate), keyEquivalent: "q"))
        return menu
    }

    private func mainMenu() -> NSMenu {
        let bar = NSMenu()
        let entry = NSMenuItem()
        entry.submenu = optionsMenu()       // macOS titles the first menu with the app's name
        bar.addItem(entry)
        return bar
    }

    private func item(_ title: String, _ action: Selector) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        return item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        for item in menu.items {
            switch item.action {
            case #selector(toggleFloat): item.state = defaults.bool(forKey: "floats") ? .on : .off
            case #selector(toggleSound): item.state = soundEnabled ? .on : .off
            case #selector(pickSize): item.state = item.representedObject as? Double == defaults.double(forKey: "size") ? .on : .off
            case #selector(toggleLogin): item.state = SMAppService.mainApp.status == .enabled ? .on : .off
            default: break
            }
        }
    }

    @objc private func toggleFloat() {
        defaults.set(!defaults.bool(forKey: "floats"), forKey: "floats")
        applyLevel()
        window.orderFront(nil)
    }

    @objc private func toggleSound() {
        web.evaluateJavaScript("document.getElementById('sound').click()")     // turning sound on doubles as a preview
    }

    @objc private func pickSize(_ sender: NSMenuItem) {
        defaults.set(sender.representedObject, forKey: "size")
        resize()
    }

    @objc private func toggleLogin() {
        do {
            let service = SMAppService.mainApp
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            NSAlert(error: error).runModal()
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()

import AppKit
import SwiftUI

// Accessory apps don't have a standard application menu to supply ⌘W and ⌘Q.
private final class ControlWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command {
            switch event.charactersIgnoringModifiers {
            case "w": performClose(nil); return true
            case "q": NSApp.terminate(nil); return true
            default: break
            }
        }
        return super.performKeyEquivalent(with: event)
    }
}

@main @MainActor
struct PiPShift {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let controller = Controller()
    private var item: NSStatusItem!
    private var panel: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let icon = NSImage(systemSymbolName: "pip", accessibilityDescription: "PiP Shift") {
            icon.isTemplate = true
            item.button?.image = icon
        } else {
            item.length = NSStatusItem.variableLength
            item.button?.title = "PiP"
        }
        item.button?.toolTip = "PiP Shift"
        let menu = NSMenu()
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu
        controller.start()
        showPanel()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        controller.refreshAccess()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showPanel()
        return true
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        @discardableResult
        func add(_ title: String, action: Selector? = nil, key: String = "", enabled: Bool = true) -> NSMenuItem {
            let command = NSMenuItem(title: title, action: action, keyEquivalent: key)
            command.target = self
            command.isEnabled = enabled && action != nil
            menu.addItem(command)
            return command
        }
        add(controller.activity.title)
        menu.addItem(.separator())
        add(controller.automatic ? "Pause Auto-adjust" : "Resume Auto-adjust", action: #selector(toggle))
        let realTime = add("Real-time Mode", action: #selector(toggleRealTime), enabled: !controller.choosing)
        realTime.state = controller.realTime ? .on : .off
        realTime.toolTip = "Faster checks during Auto-adjust use more CPU and battery."
        let snap = add("Instant Snap", action: #selector(toggleInstantSnap), enabled: !controller.choosing)
        snap.state = controller.instantSnap ? .on : .off
        snap.toolTip = "Ask Chrome to skip the slide animation."
        add("Check Now", action: #selector(checkNow), enabled: controller.ready && !controller.choosing)
        add(controller.ready ? "Open PiP Shift…" : "Finish Setup…", action: #selector(showPanel), key: ",")
        menu.addItem(.separator())
        add("Quit PiP Shift", action: #selector(quit), key: "q")
    }

    @objc private func showPanel() {
        if panel == nil {
            let content = NSHostingView(rootView: Panel(controller: controller) { [weak self] in
                self?.panel?.performClose(nil)
            })
            content.safeAreaRegions = []
            let window = ControlWindow(contentRect: NSRect(origin: .zero, size: content.fittingSize),
                                       styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                                       backing: .buffered, defer: false)
            window.title = "PiP Shift"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isReleasedWhenClosed = false
            window.isMovableByWindowBackground = true
            window.contentView = content
            window.center()
            panel = window
        }
        NSApp.activate(ignoringOtherApps: true)
        panel?.makeKeyAndOrderFront(nil)
    }

    @objc private func toggle() { controller.setAutomatic(!controller.automatic) }
    @objc private func toggleRealTime() { controller.setRealTime(!controller.realTime) }
    @objc private func toggleInstantSnap() { controller.setInstantSnap(!controller.instantSnap) }
    @objc private func checkNow() { controller.start(checkNow: true) }
    @objc private func quit() { NSApp.terminate(nil) }
}

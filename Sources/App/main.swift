import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    let store = TodoStore()
    let sync = ReminderSync()
    var statusItem: NSStatusItem!
    let popover = NSPopover()

    /// The James Webb Space Telescope (tools/bake-telescope.py), made for exactly the pixels it takes up in the menu bar.
    let icon = Bundle.main.image(forResource: "telescope")
    var iconTimer: Timer? // runs only while the icon celebrates
    var excitedUntil = Date.distantPast

    func applicationDidFinishLaunching(_ note: Notification) {
        LoginItem.enableOnFirstRun()
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let b = statusItem.button {
            b.imagePosition = .imageLeft
            b.imageScaling = .scaleNone // the default shrinks the icon to ~17pt
            b.target = self
            b.action = #selector(togglePopover)
        }

        let host = NSHostingController(rootView: ContentView(store: store))
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        popover.behavior = .transient
        popover.animates = true
        popover.appearance = NSAppearance(named: .darkAqua)
        if #available(macOS 14, *) { popover.hasFullSizeContent = true } // the sky also fills the arrow
        popover.delegate = self

        store.onChange = { [weak self] in self?.updateButton(); self?.sync.request() }
        sync.start()
        AgendaModel.shared.start()
        store.onAllDone = { [weak self] in
            self?.celebrateIcon()
            self?.showCelebration()
        }
        updateButton()
    }

    func updateButton() {
        guard let b = statusItem?.button else { return }
        drawIcon()
        let n = store.remaining
        b.attributedTitle = n == 0 ? NSAttributedString() : NSAttributedString(
            string: " \(n)", attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)])
        b.toolTip = store.todos.isEmpty ? "할 일 없음" : (n == 0 ? "전부 끝!" : "할 일 \(n)개 남음")
    }

    func celebrateIcon() {
        excitedUntil = Date().addingTimeInterval(3.5)
        iconTimer?.invalidate()
        let timer = Timer(timeInterval: 1 / 30, repeats: true) { [weak self] timer in
            guard let self else { return timer.invalidate() }
            if Date() >= self.excitedUntil { timer.invalidate() }
            self.drawIcon()
        }
        RunLoop.main.add(timer, forMode: .common)
        iconTimer = timer
    }

    /// As it is while something is left to do, dim when nothing is, and with light running over it when everything gets done.
    func drawIcon() {
        guard let b = statusItem?.button, let icon else { return }
        let left = excitedUntil.timeIntervalSinceNow
        if left <= 0 && store.remaining > 0 { b.image = icon; return }
        b.image = NSImage(size: icon.size, flipped: false) { r in
            icon.draw(in: r, from: .zero, operation: .sourceOver, fraction: left > 0 ? 1 : 0.45)
            guard left > 0 else { return true }
            let x = r.width * (1.4 - 1.8 * (left / 1.1).truncatingRemainder(dividingBy: 1)) // left to right, a bit over three times
            NSGraphicsContext.current?.compositingOperation = .sourceAtop // only on the telescope, not around it
            NSGradient(colors: [.clear, .white.withAlphaComponent(0.85), .clear])?
                .draw(in: NSRect(x: x - 8, y: 0, width: 16, height: r.height), angle: 0)
            return true
        }
    }

    func popoverWillShow(_ note: Notification) { PanelState.shared.open = true }
    func popoverDidClose(_ note: Notification) { PanelState.shared.open = false }

    @objc func togglePopover() {
        if popover.isShown {
            popover.performClose(nil)
        } else {
            show()
            NSApp.activate(ignoringOtherApps: true)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    func show() {
        guard let b = statusItem.button else { return }
        popover.show(relativeTo: b.bounds, of: b, preferredEdge: .minY)
    }

    /// When the last item is checked off while the panel is closed (CLI / Claude Code), pop a small card under
    /// the icon. It's a non-activating panel that never becomes key, so it can't steal what the user is typing.
    var cheerPanel: NSPanel?
    func showCelebration() {
        guard !popover.isShown, let b = statusItem.button, let bw = b.window else { return }
        cheerPanel?.orderOut(nil)
        let size = NSSize(width: 230, height: 150)
        let iconFrame = bw.convertToScreen(b.convert(b.bounds, to: nil))
        let panel = NSPanel(contentRect: NSRect(x: iconFrame.midX - size.width / 2, y: iconFrame.minY - size.height - 6,
                                                width: size.width, height: size.height),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .transient]
        panel.contentView = NSHostingView(rootView: CheerCard())
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.2; panel.animator().alphaValue = 1 }
        cheerPanel = panel
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) { [weak self, weak panel] in
            guard let panel else { return }
            NSAnimationContext.runAnimationGroup({ $0.duration = 0.4; panel.animator().alphaValue = 0 }) {
                panel.orderOut(nil)
                if self?.cheerPanel === panel { self?.cheerPanel = nil }
            }
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)

// Never shown (accessory app), but without an Edit menu ⌘C/⌘V/⌘Z do nothing in the text boxes.
let edit = NSMenu(title: "Edit")
edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
let editItem = NSMenuItem()
editItem.submenu = edit
app.mainMenu = NSMenu()
app.mainMenu?.addItem(editItem)
app.run()

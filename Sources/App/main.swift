import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    let store = TodoStore()
    let sync = ReminderSync()
    var statusItem: NSStatusItem!
    let popover = NSPopover()

    var iconTimer: Timer?
    var lastIcon = "" // what the icon last drew; redraw only when it changes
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
            self?.excitedUntil = Date().addingTimeInterval(3.5)
            self?.showCelebration()
        }
        updateButton()

        // Animate the menu bar icon. 12 fps at rest: it moves so slowly that more would not show.
        let timer = Timer(timeInterval: 1 / 30, repeats: true) { [weak self] _ in self?.tickIcon() }
        RunLoop.main.add(timer, forMode: .common)
        iconTimer = timer
    }

    func updateButton() {
        guard let b = statusItem?.button else { return }
        lastIcon = ""; tickIcon()
        let n = store.remaining
        b.attributedTitle = n == 0 ? NSAttributedString() : NSAttributedString(
            string: " \(n)", attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)])
        b.toolTip = store.todos.isEmpty ? "할 일 없음" : (n == 0 ? "전부 끝!" : "할 일 \(n)개 남음")
    }

    func tickIcon() {
        guard let b = statusItem?.button else { return }
        let t = Date().timeIntervalSinceReferenceDate
        let excited = Date() < excitedUntil
        let asleep = !excited && store.remaining == 0 // nothing left to do: the nebula goes dim
        let key = excited ? "\(t)" : asleep ? "asleep" : "\(Int(t * 12))"
        if key == lastIcon { return }
        lastIcon = key
        let h: CGFloat = 30, w = (h * NebulaArt.aspect).rounded() // the nebula fills 25 of it, the rest is for what flies out
        let scale = b.window?.backingScaleFactor ?? 2
        guard let img = NebulaArt.image(Int(w * scale), Int(h * scale), t: t, excited: excited, asleep: asleep) else { return }
        b.image = NSImage(cgImage: img, size: NSSize(width: w, height: h))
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

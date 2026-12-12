import AppKit
import Combine
import SwiftUI

@main
struct PulsarApp {
    @MainActor
    static func main() {
        let application = NSApplication.shared
        let delegate = PulsarDelegate()
        application.setActivationPolicy(.accessory)
        application.delegate = delegate
        withExtendedLifetime(delegate) { application.run() }
    }
}

@MainActor
private final class PulsarDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate, NSWindowDelegate {
    private let monitor = MonitorModel()
    private let themes = ThemeStore()
    private let popover = NSPopover()
    private var externalClickMonitor: Any?
    private var localClickMonitor: Any?
    private var statusItem: NSStatusItem?
    private var statusUpdates: AnyCancellable?
    private var themeUpdates: AnyCancellable?
    private var dashboard: NSWindow?
    private var reactivatesAfterResigning = false
    /// SF Symbol name in the status item, or `pulse` for the Pulsar mark.
    private var currentIcon: String?

    func applicationDidFinishLaunching(_ notification: Notification) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem = item
        item.autosaveName = "Temper"
        item.button?.target = self
        item.button?.action = #selector(togglePopover)
        item.button?.imagePosition = .imageLeading

        let content = Themed(store: themes) {
            MenuPanelView(monitor: monitor, themes: themes, openDashboard: { [weak self] in
                self?.showDashboard()
            }, quit: {
                NSApp.terminate(nil)
            })
        }
        let hosting = NSHostingController(rootView: content)
        popover.contentViewController = hosting
        popover.delegate = self
        popover.behavior = .transient
        popover.contentSize = hosting.view.fittingSize

        statusUpdates = Publishers.CombineLatest4(
            monitor.$snapshot, monitor.$menuDisplay, monitor.$showsMenuValue, monitor.$temperatureUnit
        )
        .sink { [weak self] snapshot, display, showsValue, unit in
            self?.updateStatus(snapshot: snapshot, display: showsValue ? display : nil, unit: unit)
        }

        themeUpdates = Publishers.CombineLatest(themes.$themeID, themes.$appearance)
            .receive(on: RunLoop.main)
            .sink { [weak self] _, _ in self?.applyAppearance() }
        applyAppearance()

        installMainMenu()
        monitor.start()
    }

    /// Fixed themes are dark. Adaptive ones follow the chosen appearance, or the system.
    private func applyAppearance() {
        let appearance = themes.nsAppearance
        popover.appearance = appearance
        popover.contentViewController?.view.appearance = appearance
        dashboard?.appearance = appearance
        if popover.isShown, let content = popover.contentViewController?.view {
            content.layoutSubtreeIfNeeded()
            popover.contentSize = content.fittingSize
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showDashboard()
        return false
    }

    @objc private func togglePopover() {
        if popover.isShown {
            popover.performClose(nil)
            return
        }
        guard let button = statusItem?.button, let content = popover.contentViewController?.view else { return }
        monitor.refresh()
        popover.contentSize = content.fittingSize
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    func popoverWillShow(_ notification: Notification) {
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]

        // A menu bar app can show its popover while another app stays active.
        externalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: clicks) { [weak self] _ in
            self?.popover.close()
        }
        localClickMonitor = NSEvent.addLocalMonitorForEvents(matching: clicks) { [weak self] event in
            self?.dismissPopoverForLocalClick(event)
            return event
        }
    }

    func popoverWillClose(_ notification: Notification) {
        if let monitor = externalClickMonitor {
            NSEvent.removeMonitor(monitor)
            externalClickMonitor = nil
        }
        if let monitor = localClickMonitor {
            NSEvent.removeMonitor(monitor)
            localClickMonitor = nil
        }
    }

    private func dismissPopoverForLocalClick(_ event: NSEvent) {
        guard let popoverWindow = popover.contentViewController?.view.window else { return }
        if let window = event.window,
           window === popoverWindow || window.parent === popoverWindow || window === statusItem?.button?.window {
            return
        }
        popover.close()
    }

    /// A `nil` display shows only the Pulsar mark, keeping readings for the popover.
    private func updateStatus(snapshot: MonitorSnapshot?, display: MenuDisplay?, unit: TemperatureUnit) {
        guard let button = statusItem?.button else { return }
        let symbol = display?.symbol
        let icon = symbol ?? "pulse"
        if currentIcon != icon {
            if let symbol {
                let configuration = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
                let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
                    .withSymbolConfiguration(configuration)
                image?.isTemplate = true
                button.image = image
            } else {
                button.image = PulseIcon.image
            }
            currentIcon = icon
        }

        let value = display?.value(in: snapshot, unit: unit)
        button.attributedTitle = NSAttributedString(
            string: value ?? "",
            attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)]
        )
        let temperature = display == .temperature ? snapshot?.temperature : nil
        let title = temperature?.title ?? display?.title ?? ""
        button.setAccessibilityLabel(value.map { "Pulsar, \(title), \($0)" } ?? "Pulsar")
        button.toolTip = value.map {
            "Pulsar · \(title): \($0)" + (temperature.map { "\n\($0.summary)" } ?? "")
        } ?? "Pulsar"
    }

    @objc private func showDashboard() {
        popover.performClose(nil)
        let window = dashboard ?? makeDashboard()
        dashboard = window
        // While the dashboard is open, Pulsar joins the Dock and Cmd+Tab so its window can't get lost.
        let joinsDockWhileActive = NSApp.isActive && NSApp.activationPolicy() == .accessory
        NSApp.setActivationPolicy(.regular)
        if joinsDockWhileActive {
            // Opened from Finder or Spotlight, Pulsar is already active and keeps the previous app's menu bar.
            // Hiding lets that app take over; `applicationDidResignActive` then brings Pulsar back with its own menu.
            reactivatesAfterResigning = true
            NSApp.hide(nil)
        } else {
            // The popover leaves Pulsar inactive, and a cooperative `activate()` is often refused then.
            NSApp.activate(ignoringOtherApps: true)
        }
        window.makeKeyAndOrderFront(nil)
    }

    func applicationDidResignActive(_ notification: Notification) {
        guard reactivatesAfterResigning else { return }
        reactivatesAfterResigning = false
        NSApp.activate(ignoringOtherApps: true)
        dashboard?.makeKeyAndOrderFront(nil)
    }

    /// Closing the dashboard turns Pulsar back into a menu bar app.
    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow, window === dashboard else { return }
        NSApp.setActivationPolicy(.accessory)
    }

    private func makeDashboard() -> NSWindow {
        let size = NSSize(width: 960, height: 650)
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Pulsar"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.appearance = themes.nsAppearance
        // The SwiftUI backdrop paints solid themes and lets glass themes show the desktop.
        window.isOpaque = false
        window.backgroundColor = .clear
        let hosting = NSHostingController(rootView: Themed(store: themes) { DashboardView(monitor: monitor) })
        hosting.sizingOptions = []
        window.contentViewController = hosting
        window.minSize = NSSize(width: 720, height: 585)
        window.setContentSize(size)
        window.center()
        window.setFrameAutosaveName("TemperDashboardWindow")
        return window
    }

    private func installMainMenu() {
        let main = NSMenu()
        let app = NSMenuItem()
        let appMenu = NSMenu(title: "Pulsar")
        let open = NSMenuItem(title: "Abrir painel", action: #selector(showDashboard), keyEquivalent: "1")
        open.target = self
        appMenu.addItem(open)
        let summary = NSMenuItem(title: "Mostrar resumo da barra", action: #selector(togglePopover), keyEquivalent: "2")
        summary.target = self
        appMenu.addItem(summary)
        appMenu.addItem(withTitle: "Fechar painel", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Encerrar Pulsar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        app.submenu = appMenu
        main.addItem(app)
        NSApp.mainMenu = main
    }
}

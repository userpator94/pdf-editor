import AppKit
import SwiftUI
import UniformTypeIdentifiers

@main
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {

    var recentSubmenu: NSMenu?
    private var welcomeController: NSWindowController?

    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if SelfTest.runSignatureTestIfRequested() {
            exit(0)
        }
        _ = MainMenu.install(appDelegate: self)
        NSApp.activate(ignoringOtherApps: true)

        // Открытие PDF, переданных аргументами (для тестов и запуска из терминала).
        var openedAny = false
        for arg in CommandLine.arguments.dropFirst() where arg.lowercased().hasSuffix(".pdf") {
            open(url: URL(fileURLWithPath: arg))
            openedAny = true
        }

        if CommandLine.arguments.contains("--uitest") {
            SelfTest.runIfRequested()
            return
        }

        if CommandLine.arguments.contains("--smoke") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                NSApp.terminate(nil)
            }
            return
        }

        if !openedAny && NSDocumentController.shared.documents.isEmpty {
            showWelcome()
        }
    }

    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool { false }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag || NSDocumentController.shared.documents.isEmpty {
            showWelcome()
        }
        return true
    }

    func application(_ sender: NSApplication, openFile filename: String) -> Bool {
        open(url: URL(fileURLWithPath: filename))
        return true
    }

    func application(_ sender: NSApplication, openFiles filenames: [String]) {
        for filename in filenames {
            open(url: URL(fileURLWithPath: filename))
        }
        sender.reply(toOpenOrPrint: .success)
    }

    // MARK: - Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === recentSubmenu else { return }
        menu.removeAllItems()
        let urls = NSDocumentController.shared.recentDocumentURLs
        if urls.isEmpty {
            let item = menu.addItem(withTitle: "Нет недавних документов", action: nil, keyEquivalent: "")
            item.isEnabled = false
        } else {
            for url in urls {
                let item = menu.addItem(withTitle: url.lastPathComponent,
                                        action: #selector(openRecentDocument(_:)),
                                        keyEquivalent: "")
                item.representedObject = url
                item.image = NSImage(systemSymbolName: "doc", accessibilityDescription: nil)
            }
            menu.addItem(.separator())
            menu.addItem(withTitle: "Очистить список",
                         action: #selector(clearRecentDocuments(_:)),
                         keyEquivalent: "")
        }
    }

    @objc func clearRecentDocuments(_ sender: Any?) {
        NSDocumentController.shared.clearRecentDocuments(nil)
    }

    @objc func openRecentDocument(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        open(url: url)
    }

    @objc func openDocument(_ sender: Any?) {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf]
        panel.allowsMultipleSelection = true
        panel.message = "Выберите PDF-документ"
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            open(url: url)
        }
    }

    // MARK: - Opening

    func open(url: URL) {
        do {
            let doc = try PDFDocumentFile(contentsOf: url, ofType: PDFDocumentFile.pdfType)
            NSDocumentController.shared.addDocument(doc)
            doc.makeWindowControllers()
            doc.showWindows()
            NSDocumentController.shared.noteNewRecentDocumentURL(url)
            welcomeController?.close()
        } catch {
            Dialogs.showError(error)
        }
    }

    // MARK: - Welcome

    func showWelcome() {
        if let existing = welcomeController, existing.window?.isVisible == true {
            existing.window?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 520, height: 360),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        window.title = "PDF Editor"
        window.center()
        window.isReleasedWhenClosed = false
        let hosting = NSHostingController(
            rootView: WelcomeView(openAction: { [weak self] in self?.openDocument(nil) },
                                  openURL: { [weak self] url in self?.open(url: url) })
        )
        hosting.sizingOptions = []
        window.contentViewController = hosting
        window.setContentSize(NSSize(width: 540, height: 400))
        let controller = NSWindowController(window: window)
        welcomeController = controller
        controller.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

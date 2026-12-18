import SwiftUI
import AppKit

/// NSButton фиксированного размера для компактных иконок тулбара.
final class FixedSizeButton: NSButton {
    override var intrinsicContentSize: NSSize { NSSize(width: 24, height: 22) }
}

/// Кнопка-иконка тулбара.
/// Внутри — AppKit NSButton с `toolTip` (SwiftUI `.help` в этой среде не работает).
/// Снаружи — фиксированный SwiftUI-размер, чтобы NSViewRepresentable не растягивался.
struct TBButton: View {
    let symbol: String
    let help: String
    var disabled: Bool = false
    let action: () -> Void

    init(_ symbol: String, _ help: String, disabled: Bool = false, action: @escaping () -> Void) {
        self.symbol = symbol
        self.help = help
        self.disabled = disabled
        self.action = action
    }

    var body: some View {
        TBButtonRepresentable(symbol: symbol, help: help, disabled: disabled, action: action)
            .frame(width: 24, height: 22)
    }
}

private struct TBButtonRepresentable: NSViewRepresentable {
    let symbol: String
    let help: String
    let disabled: Bool
    let action: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(action: action) }

    func makeNSView(context: Context) -> NSButton {
        let button = FixedSizeButton(frame: NSRect(x: 0, y: 0, width: 24, height: 22))
        button.isBordered = false
        button.setButtonType(.momentaryChange)
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleProportionallyDown
        button.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: help)
        button.toolTip = help
        button.target = context.coordinator
        button.action = #selector(Coordinator.handleClick(_:))
        button.isEnabled = !disabled
        return button
    }

    func updateNSView(_ button: NSButton, context: Context) {
        context.coordinator.action = action
        button.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: help)
        button.toolTip = help
        button.isEnabled = !disabled
    }

    final class Coordinator: NSObject {
        var action: () -> Void
        init(action: @escaping () -> Void) { self.action = action }
        @objc func handleClick(_ sender: Any?) { action() }
    }
}

/// Иконка-меню (например, «+») с нативным тултипом.
struct TooltipMenuButton: View {
    struct Item {
        let title: String
        let action: () -> Void
        init(title: String, action: @escaping () -> Void) {
            self.title = title
            self.action = action
        }
    }

    let symbol: String
    let help: String
    let items: [Item]

    var body: some View {
        TooltipMenuButtonRepresentable(symbol: symbol, help: help, items: items)
            .frame(width: 24, height: 22)
    }
}

private struct TooltipMenuButtonRepresentable: NSViewRepresentable {
    let symbol: String
    let help: String
    let items: [TooltipMenuButton.Item]

    func makeCoordinator() -> Coordinator { Coordinator(items: items) }

    func makeNSView(context: Context) -> NSButton {
        let button = FixedSizeButton(frame: NSRect(x: 0, y: 0, width: 24, height: 22))
        button.isBordered = false
        button.setButtonType(.momentaryChange)
        button.imagePosition = .imageOnly
        button.imageScaling = .scaleProportionallyDown
        button.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: help)
        button.toolTip = help
        button.target = context.coordinator
        button.action = #selector(Coordinator.showMenu(_:))
        return button
    }

    func updateNSView(_ button: NSButton, context: Context) {
        context.coordinator.items = items
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: help)
        button.toolTip = help
    }

    final class Coordinator: NSObject {
        var items: [TooltipMenuButton.Item]
        init(items: [TooltipMenuButton.Item]) { self.items = items }

        @objc func showMenu(_ sender: NSButton) {
            let menu = NSMenu()
            for (index, item) in items.enumerated() {
                let menuItem = NSMenuItem(title: item.title,
                                          action: #selector(runItem(_:)),
                                          keyEquivalent: "")
                menuItem.target = self
                menuItem.tag = index
                menu.addItem(menuItem)
            }
            _ = menu.popUp(positioning: nil,
                           at: NSPoint(x: 0, y: 0),
                           in: sender)
        }

        @objc func runItem(_ sender: NSMenuItem) {
            guard sender.tag >= 0, sender.tag < items.count else { return }
            items[sender.tag].action()
        }
    }
}

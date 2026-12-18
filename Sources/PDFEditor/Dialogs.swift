import AppKit
import UniformTypeIdentifiers
import PDFEditorCore

/// Вспомогательные диалоги (алерты и панели).
enum Dialogs {

    static func showError(_ error: Error) {
        let alert = NSAlert()
        alert.alertStyle = .critical
        alert.messageText = "Ошибка"
        alert.informativeText = error.localizedDescription
        alert.runModal()
    }

    static func showInfo(_ message: String) {
        let alert = NSAlert()
        alert.alertStyle = .informational
        alert.messageText = "PDF Editor"
        alert.informativeText = message
        alert.runModal()
    }

    /// Спрашивает диапазон страниц. Пустая строка или "Отмена" -> nil.
    static func promptPageRange(defaultText: String, total: Int) -> String? {
        let alert = NSAlert()
        alert.messageText = "Диапазон страниц"
        alert.informativeText = "Оставьте пустым, чтобы взять все страницы (всего: \(total)).\nНапример: 1-3, 5, 8-10"
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Отмена")

        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
        field.stringValue = defaultText
        field.placeholderString = "Все страницы"
        alert.accessoryView = field
        alert.window.initialFirstResponder = field

        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        return field.stringValue
    }

    struct ExportOptions {
        let format: ExportFormat
        let dpi: CGFloat
    }

    /// Спрашивает формат и разрешение экспорта.
    static func promptExportOptions() -> ExportOptions? {
        let alert = NSAlert()
        alert.messageText = "Экспорт страниц"
        alert.informativeText = "Выберите формат и разрешение"
        alert.addButton(withTitle: "Экспорт")
        alert.addButton(withTitle: "Отмена")

        let stack = NSStackView(frame: NSRect(x: 0, y: 0, width: 260, height: 60))
        stack.orientation = .vertical
        stack.spacing = 8

        let formatPopup = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 260, height: 25))
        formatPopup.addItems(withTitles: ExportFormat.allCases.map(\.displayName))

        let dpiPopup = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 260, height: 25))
        dpiPopup.addItems(withTitles: ["72", "150", "300"])

        stack.addArrangedSubview(formatPopup)
        stack.addArrangedSubview(dpiPopup)
        alert.accessoryView = stack

        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        let format = ExportFormat.allCases[formatPopup.indexOfSelectedItem]
        let dpiValues: [CGFloat] = [72, 150, 300]
        let dpi = dpiValues[dpiPopup.indexOfSelectedItem]
        return ExportOptions(format: format, dpi: dpi)
    }
}

import AppKit
import PDFKit
import UniformTypeIdentifiers
import PDFEditorCore

/// NSDocument-обёртка вокруг `DocumentModel`.
/// Действия меню и тулбара реализованы здесь, потому что NSDocument гарантированно
/// входит в цепочку ответчиков (responder chain) активного окна документа.
final class PDFDocumentFile: NSDocument {

    static let pdfType = "PDF"

    let model = DocumentModel()

    override init() {
        super.init()
        model.onModelChange = { [weak self] in
            self?.updateChangeCount(.changeDone)
        }
    }

    // MARK: - NSDocument

    override func makeWindowControllers() {
        let controller = DocumentWindowController(model: model, document: self)
        addWindowController(controller)
    }

    override func read(from data: Data, ofType typeName: String) throws {
        model.load(data: data)
    }

    override func data(ofType typeName: String) throws -> Data {
        try model.data()
    }

    override var windowNibName: NSNib.Name? { nil }

    // MARK: - Window helpers

    var activePDFView: PDFView? {
        (windowControllers.first as? DocumentWindowController)?.pdfView
    }

    // MARK: - Save protection (цифровые подписи)

    override func save(_ sender: Any?) {
        guard confirmSaveWithSignatures() else { return }
        super.save(sender)
    }

    override func saveAs(_ sender: Any?) {
        guard confirmSaveWithSignatures() else { return }
        super.saveAs(sender)
    }

    private func confirmSaveWithSignatures() -> Bool {
        guard model.hasSignatures else { return true }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = "В документе есть цифровая подпись"
        alert.informativeText = model.signaturesModified
            ? "Документ уже изменён, подпись недействительна. Сохранение перезапишет файл. Продолжить?"
            : "Сохранение изменит файл и сделает подпись недействительной. Продолжить?"
        alert.addButton(withTitle: "Отмена")
        alert.addButton(withTitle: "Сохранить всё равно")
        return alert.runModal() == .alertSecondButtonReturn
    }

    // MARK: - Undo / Redo

    @objc func undo(_ sender: Any?) { model.undoManager.undo() }
    @objc func redo(_ sender: Any?) { model.undoManager.redo() }

    // MARK: - Page actions

    @objc func rotateClockwise(_ sender: Any?) {
        model.rotatePages(model.selectedOrCurrentIndexes, clockwise: true)
    }
    @objc func rotateCounterclockwise(_ sender: Any?) {
        model.rotatePages(model.selectedOrCurrentIndexes, clockwise: false)
    }
    @objc func deletePages(_ sender: Any?) {
        model.deletePages(model.selectedOrCurrentIndexes)
    }
    @objc func duplicatePages(_ sender: Any?) {
        model.duplicatePages(model.selectedOrCurrentIndexes)
    }
    @objc func insertBlankPage(_ sender: Any?) {
        model.insertBlankPage(at: model.currentPageIndex + 1)
    }

    @objc func extractPages(_ sender: Any?) { extractSelected() }
    func extractSelected() {
        let indexes = model.selectedOrCurrentIndexes
        guard !indexes.isEmpty else { return }
        do {
            let doc = try model.extractPages(indexes)
            guard let data = doc.dataRepresentation() else { throw DocumentError.cannotSave }
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.pdf]
            panel.nameFieldStringValue = suggestedName(suffix: "выбранные страницы")
            guard panel.runModal() == .OK, let url = panel.url else { return }
            try data.write(to: url, options: .atomic)
            NSDocumentController.shared.noteNewRecentDocumentURL(url)
            open(url: url)
        } catch {
            Dialogs.showError(error)
        }
    }

    @objc func insertPagesFromPDF(_ sender: Any?) { insertPagesFromPDF() }
    func insertPagesFromPDF() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.pdf]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let source = PDFDocument(url: url) else {
            Dialogs.showError(DocumentError.noDocument)
            return
        }
        let rangeText = Dialogs.promptPageRange(defaultText: "", total: source.pageCount)
        let indexes: [Int]
        do {
            if let rangeText, !rangeText.trimmingCharacters(in: .whitespaces).isEmpty {
                indexes = PageRange.zeroBased(try PageRange.parse(rangeText, pageCount: source.pageCount))
            } else {
                indexes = Array(0..<source.pageCount)
            }
        } catch {
            Dialogs.showError(error)
            return
        }
        model.insertPages(from: source, indexes: indexes, after: model.currentPageIndex)
    }

    @objc func insertImageAsPage(_ sender: Any?) { insertImageAsPage() }
    func insertImageAsPage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg, .tiff, .heic]
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        let images = panel.urls.compactMap { NSImage(contentsOf: $0) }
        guard !images.isEmpty else { return }
        model.insertImagePages(images, after: model.currentPageIndex)
    }

    @objc func exportPages(_ sender: Any?) { exportSelectedPages() }
    func exportSelectedPages() {
        guard model.pageCount > 0 else { return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Экспортировать"
        panel.message = "Выберите папку для экспорта страниц"
        guard panel.runModal() == .OK, let directory = panel.url else { return }

        guard let options = Dialogs.promptExportOptions() else { return }
        let rangeText = Dialogs.promptPageRange(defaultText: "", total: model.pageCount)
        let indexes: [Int]
        do {
            if let rangeText, !rangeText.trimmingCharacters(in: .whitespaces).isEmpty {
                indexes = PageRange.zeroBased(try PageRange.parse(rangeText, pageCount: model.pageCount))
            } else {
                indexes = Array(0..<model.pageCount)
            }
        } catch {
            Dialogs.showError(error)
            return
        }
        do {
            let base = suggestedBaseName()
            let written = try ExportService.exportPages(
                of: model.document!,
                indexes: indexes,
                to: directory,
                format: options.format,
                dpi: options.dpi,
                jpegQuality: 0.85,
                baseName: base
            )
            Dialogs.showInfo("Экспортировано файлов: \(written.count)")
        } catch {
            Dialogs.showError(error)
        }
    }

    override func printDocument(_ sender: Any?) { printDocument() }
    func printDocument() {
        guard let pdfView = activePDFView else { return }
        pdfView.print(with: NSPrintInfo.shared, autoRotate: true)
    }

    // MARK: - Zoom & search

    @objc func zoomIn(_ sender: Any?) { activePDFView?.zoomIn(sender) }
    @objc func zoomOut(_ sender: Any?) { activePDFView?.zoomOut(sender) }
    @objc func zoomToFit(_ sender: Any?) {
        guard let pdfView = activePDFView else { return }
        pdfView.autoScales = true
    }
    @objc func find(_ sender: Any?) {
        model.searchFocused = true
    }
    @objc func findNext(_ sender: Any?) {
        guard !model.searchMatches.isEmpty else { return }
        model.searchIndex = (model.searchIndex + 1) % model.searchMatches.count
        activePDFView?.go(to: model.searchMatches[model.searchIndex])
    }
    @objc func findPrevious(_ sender: Any?) {
        guard !model.searchMatches.isEmpty else { return }
        model.searchIndex = (model.searchIndex - 1 + model.searchMatches.count) % model.searchMatches.count
        activePDFView?.go(to: model.searchMatches[model.searchIndex])
    }

    // MARK: - Panels

    @objc func toggleThumbnails(_ sender: Any?) { model.showThumbnails.toggle() }
    @objc func toggleInspector(_ sender: Any?) { model.showInspector.toggle() }

    // MARK: - Helpers

    private func suggestedBaseName() -> String {
        let name = fileURL?.deletingPathExtension().lastPathComponent ?? "document"
        return name.isEmpty ? "document" : name
    }

    private func suggestedName(suffix: String) -> String {
        "\(suggestedBaseName()) — \(suffix).pdf"
    }

    func open(url: URL) {
        do {
            let doc = try PDFDocumentFile(contentsOf: url, ofType: Self.pdfType)
            NSDocumentController.shared.addDocument(doc)
            doc.makeWindowControllers()
            doc.showWindows()
            NSDocumentController.shared.noteNewRecentDocumentURL(url)
        } catch {
            Dialogs.showError(error)
        }
    }

    // MARK: - Validation

    override func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        let action = menuItem.action
        switch action {
        case #selector(undo(_:)):
            return model.undoManager.canUndo
        case #selector(redo(_:)):
            return model.undoManager.canRedo
        case #selector(rotateClockwise(_:)), #selector(rotateCounterclockwise(_:)),
             #selector(deletePages(_:)), #selector(duplicatePages(_:)),
             #selector(extractPages(_:)), #selector(exportPages(_:)),
             #selector(printDocument(_:)), #selector(zoomIn(_:)), #selector(zoomOut(_:)),
             #selector(zoomToFit(_:)), #selector(find(_:)):
            return model.pageCount > 0
        case #selector(insertBlankPage(_:)), #selector(insertPagesFromPDF(_:)),
             #selector(insertImageAsPage(_:)):
            return model.pageCount > 0
        default:
            return true
        }
    }
}

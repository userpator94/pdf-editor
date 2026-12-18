import AppKit
import SwiftUI
import PDFKit
import PDFEditorCore

/// Оконный контроллер документа: содержит SwiftUI-интерфейс и хранит ссылку на PDFView.
final class DocumentWindowController: NSWindowController {

    private let model: DocumentModel
    private let doc: PDFDocumentFile
    weak var pdfView: PDFView?

    init(model: DocumentModel, document: PDFDocumentFile) {
        self.model = model
        self.doc = document

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1180, height: 780),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.center()
        window.setFrameAutosaveName("PDFEditorWindow")
        window.minSize = NSSize(width: 820, height: 560)
        window.isReleasedWhenClosed = false

        super.init(window: window)

        let content = ContentView(model: model, document: doc) { [weak self] pdfView in
            self?.pdfView = pdfView
        }
        let hosting = NSHostingController(rootView: content)
        hosting.sizingOptions = []
        window.contentViewController = hosting
        window.setContentSize(NSSize(width: 1180, height: 780))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}

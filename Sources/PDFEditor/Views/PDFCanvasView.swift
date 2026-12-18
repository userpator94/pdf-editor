import SwiftUI
import PDFKit
import PDFEditorCore

struct PDFCanvasView: NSViewRepresentable {
    @ObservedObject var model: DocumentModel
    let onPDFViewAvailable: (PDFView) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeNSView(context: Context) -> PDFView {
        let pdfView = PDFView()
        pdfView.displayMode = .singlePageContinuous
        pdfView.displayBox = .mediaBox
        pdfView.autoScales = true
        pdfView.backgroundColor = .underPageBackgroundColor
        pdfView.document = model.document
        pdfView.delegate = context.coordinator
        context.coordinator.pdfView = pdfView
        context.coordinator.model = model
        onPDFViewAvailable(pdfView)
        return pdfView
    }

    func updateNSView(_ pdfView: PDFView, context: Context) {
        context.coordinator.model = model

        if pdfView.document !== model.document {
            pdfView.document = model.document
        }

        // Синхронизация текущей страницы
        if let current = pdfView.currentPage,
           let currentIndex = model.document?.index(for: current),
           currentIndex != model.currentPageIndex,
           let target = model.page(at: model.currentPageIndex) {
            pdfView.go(to: target)
        }

        // Поиск
        if context.coordinator.lastSearch != model.searchText {
            context.coordinator.lastSearch = model.searchText
            let query = model.searchText
            if query.isEmpty {
                pdfView.highlightedSelections = nil
                model.searchMatches = []
                model.searchIndex = 0
            } else {
                let matches = pdfView.document?.findString(query, withOptions: [.caseInsensitive]) ?? []
                model.searchMatches = matches
                model.searchIndex = 0
                pdfView.highlightedSelections = matches
                if let first = matches.first {
                    pdfView.go(to: first)
                }
            }
        }
    }

    final class Coordinator: NSObject, PDFViewDelegate {
        var model: DocumentModel
        var lastSearch = ""
        weak var pdfView: PDFView?

        init(model: DocumentModel) {
            self.model = model
            super.init()
            NotificationCenter.default.addObserver(
                self,
                selector: #selector(scaleChanged),
                name: Notification.Name.PDFViewScaleChanged,
                object: nil
            )
        }

        deinit {
            NotificationCenter.default.removeObserver(self)
        }

        @objc private func scaleChanged() {
            guard let pdfView else { return }
            DispatchQueue.main.async {
                self.model.scaleFactor = pdfView.scaleFactor
            }
        }

        func pdfViewPageChanged(_ notification: Notification) {
            guard let pdfView, let page = pdfView.currentPage,
                  let index = pdfView.document?.index(for: page) else { return }
            DispatchQueue.main.async {
                if self.model.currentPageIndex != index {
                    self.model.currentPageIndex = index
                }
            }
        }
    }
}

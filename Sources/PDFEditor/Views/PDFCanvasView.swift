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
        pdfView.pageOverlayViewProvider = context.coordinator
        context.coordinator.pdfView = pdfView
        context.coordinator.model = model
        context.coordinator.lastOverlayState = overlayState(for: model)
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

        // Обновляем оверлеи с бейджами подписей при изменении их состояния.
        let state = overlayState(for: model)
        if context.coordinator.lastOverlayState != state {
            context.coordinator.lastOverlayState = state
            pdfView.pageOverlayViewProvider = nil
            pdfView.pageOverlayViewProvider = context.coordinator
        }
    }

    private func overlayState(for model: DocumentModel) -> String {
        "\(model.signatures.count)-\(model.signaturesModified)-\(model.selectedSignatureID.map(String.init) ?? "-")"
    }

    final class Coordinator: NSObject, PDFViewDelegate, PDFPageOverlayViewProvider {
        var model: DocumentModel
        var lastSearch = ""
        var lastOverlayState = ""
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

        // MARK: - Бейджи подписей поверх страниц

        func pdfView(_ view: PDFView, overlayViewFor page: PDFPage) -> NSView? {
            guard let document = model.document else { return nil }
            let pageIndex = document.index(for: page)
            guard pageIndex >= 0, pageIndex < document.pageCount else { return nil }
            let signatures = model.signatures.filter { signature in
                guard signature.pageIndex == pageIndex, let rect = signature.pageBounds else { return false }
                return rect.width > 1 && rect.height > 1
            }
            guard !signatures.isEmpty else { return nil }

            let pageBounds = page.bounds(for: .mediaBox)
            let overlay = SignatureOverlayView(frame: NSRect(origin: .zero, size: pageBounds.size))
            overlay.autoresizingMask = []

            for signature in signatures {
                guard let rect = signature.pageBounds else { continue }
                let localRect = rect.offsetBy(dx: -pageBounds.origin.x, dy: -pageBounds.origin.y)
                let status = model.effectiveStatus(of: signature)

                let badge = NSButton(frame: NSRect(x: localRect.maxX - 14, y: localRect.maxY - 14, width: 28, height: 28))
                badge.isBordered = false
                badge.setButtonType(.momentaryChange)
                badge.imagePosition = .imageOnly
                badge.symbolConfiguration = NSImage.SymbolConfiguration(pointSize: 20, weight: .semibold)
                badge.image = NSImage(systemSymbolName: SignaturePresentation.symbol(status), accessibilityDescription: nil)
                badge.contentTintColor = SignaturePresentation.nsColor(status)

                var tip = SignaturePresentation.title(status, modified: model.signaturesModified)
                if let signer = signature.signerName { tip += " — \(signer)" }
                tip += ". Нажмите для подробностей."
                badge.toolTip = tip

                badge.target = self
                badge.action = #selector(signatureBadgeClicked(_:))
                badge.tag = signature.id
                overlay.addSubview(badge)
            }
            return overlay
        }

        @objc private func signatureBadgeClicked(_ sender: NSButton) {
            model.selectedSignatureID = sender.tag
            model.showInspector = true
        }
    }
}

/// Прозрачный оверлей страницы: клики мимо бейджа проходят к PDFView.
final class SignatureOverlayView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit === self ? nil : hit
    }
}

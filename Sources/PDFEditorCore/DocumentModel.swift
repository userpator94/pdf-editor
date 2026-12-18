import Foundation
import AppKit
import PDFKit
import Combine

public enum DocumentError: Error, LocalizedError {
    case noDocument
    case cannotSave
    case locked

    public var errorDescription: String? {
        switch self {
        case .noDocument: return "Документ не открыт"
        case .cannotSave: return "Не удалось сохранить документ"
        case .locked: return "Документ защищён паролем"
        }
    }
}

/// Единый источник состояния открытого PDF-документа.
/// Все изменения проходят через этот класс и регистрируются в `UndoManager`.
public final class DocumentModel: ObservableObject {

    // MARK: - Published state

    @Published public private(set) var document: PDFDocument?
    @Published public var isLocked = false
    @Published public var currentPageIndex = 0
    @Published public var selectedPageIndexes: Set<Int> = []
    @Published public var showThumbnails = true
    @Published public var showInspector = true
    @Published public var searchText = ""
    @Published public var searchFocused = false
    @Published public var scaleFactor: CGFloat = 1.0
    @Published public var searchMatches: [PDFSelection] = []
    @Published public var searchIndex = 0
    /// Счётчик изменений содержимого документа (операции, Undo/Redo, загрузка).
    /// Используется UI (например, миниатюрами) для инвалидации кэша.
    @Published public var revision: Int = 0

    // Криптографические подписи (проверены на исходных байтах файла при открытии).
    @Published public private(set) var signatures: [PDFSignatureInfo] = []
    @Published public var signaturesModified = false
    @Published public var selectedSignatureID: Int?

    /// Вызывается после каждой отменяемой операции (для пометки документа изменённым).
    public var onModelChange: (() -> Void)?

    /// Менеджер отмены/повтора.
    public let undoManager = UndoManager()

    public init() {}

    // MARK: - Loading / saving

    public func load(data: Data) {
        let doc = PDFDocument(data: data)
        document = doc
        isLocked = doc?.isLocked ?? false
        currentPageIndex = 0
        selectedPageIndexes = []
        undoManager.removeAllActions()
        signatures = SignatureVerifier.verify(documentData: data, pdfDocument: doc)
        signaturesModified = false
        selectedSignatureID = nil
        revision &+= 1
    }

    public func data() throws -> Data {
        guard let document else { throw DocumentError.noDocument }
        guard !document.isLocked else { throw DocumentError.locked }
        guard let data = document.dataRepresentation() else { throw DocumentError.cannotSave }
        return data
    }

    public func unlock(withPassword password: String) -> Bool {
        guard let document, document.isLocked else { return true }
        let ok = document.unlock(withPassword: password)
        if ok {
            isLocked = false
            revision &+= 1
            objectWillChange.send()
        }
        return ok
    }

    public var pageCount: Int { document?.pageCount ?? 0 }

    public var hasSignatures: Bool { !signatures.isEmpty }

    /// Итоговый статус подписей документа (nil — подписей нет).
    public var overallSignatureStatus: SignatureStatus? {
        guard !signatures.isEmpty else { return nil }
        if signaturesModified { return .invalid }
        if signatures.contains(where: { $0.status == .invalid }) { return .invalid }
        if signatures.contains(where: { $0.status == .warning }) { return .warning }
        return .valid
    }

    /// Статус подписи с учётом правок, внесённых после открытия документа.
    public func effectiveStatus(of signature: PDFSignatureInfo) -> SignatureStatus {
        signaturesModified ? .invalid : signature.status
    }

    public func signature(withID id: Int) -> PDFSignatureInfo? {
        signatures.first { $0.id == id }
    }

    // MARK: - Helpers

    /// Выбранные страницы, а если ничего не выбрано — текущая.
    public var selectedOrCurrentIndexes: [Int] {
        if !selectedPageIndexes.isEmpty {
            return selectedPageIndexes.sorted()
        }
        if pageCount > 0 {
            return [min(currentPageIndex, pageCount - 1)]
        }
        return []
    }

    private func clampState() {
        if pageCount == 0 {
            currentPageIndex = 0
            selectedPageIndexes = []
            return
        }
        currentPageIndex = min(max(currentPageIndex, 0), pageCount - 1)
        selectedPageIndexes = selectedPageIndexes.filter { $0 >= 0 && $0 < pageCount }
    }

    // MARK: - Undo plumbing (snapshot-based)

    private func performUndoable(_ name: String, _ action: () -> Void) {
        let before = document?.dataRepresentation()
        action()
        clampState()
        guard let before else { notify(markSignedModified: false); return }
        let after = document?.dataRepresentation()
        guard let after, before != after else { notify(markSignedModified: false); return }

        undoManager.registerUndo(withTarget: self) { target in
            target.restoreSnapshot(before, actionName: name, forward: after)
        }
        undoManager.setActionName(name)
        notify(markSignedModified: true)
    }

    private func restoreSnapshot(_ data: Data, actionName: String, forward: Data) {
        document = PDFDocument(data: data)
        clampState()
        undoManager.registerUndo(withTarget: self) { target in
            target.restoreSnapshot(forward, actionName: actionName, forward: data)
        }
        undoManager.setActionName(actionName)
        notify(markSignedModified: true)
    }

    private func notify(markSignedModified: Bool = true) {
        if markSignedModified && !signatures.isEmpty { signaturesModified = true }
        revision &+= 1
        objectWillChange.send()
        onModelChange?()
    }

    // MARK: - Page operations

    public func rotatePages(_ indexes: [Int], clockwise: Bool) {
        guard !indexes.isEmpty else { return }
        let delta = clockwise ? 90 : -90
        performUndoable(clockwise ? "Повернуть по часовой" : "Повернуть против часовой") {
            for i in indexes {
                guard let page = self.document?.page(at: i) else { continue }
                page.rotation = (page.rotation + delta + 360) % 360
            }
        }
    }

    public func deletePages(_ indexes: [Int]) {
        guard !indexes.isEmpty else { return }
        performUndoable("Удалить страницы") {
            for i in indexes.sorted(by: >) {
                self.document?.removePage(at: i)
            }
        }
        clampState()
    }

    public func duplicatePages(_ indexes: [Int]) {
        guard !indexes.isEmpty else { return }
        performUndoable("Дублировать страницы") {
            var inserted = 0
            for original in indexes.sorted() {
                let idx = original + inserted
                guard let page = self.document?.page(at: idx),
                      let copy = page.copy() as? PDFPage else { continue }
                self.document?.insert(copy, at: idx + 1)
                inserted += 1
            }
        }
    }

    /// Перемещает страницы из `indexes` в позицию `destination` (0-based, до удаления).
    public func movePages(_ indexes: IndexSet, to destination: Int) {
        let moving = indexes.sorted()
        guard !moving.isEmpty, let document else { return }
        performUndoable("Переместить страницы") {
            var pages: [PDFPage] = []
            for i in moving.reversed() {
                if let page = document.page(at: i) {
                    pages.insert(page, at: 0)
                }
                document.removePage(at: i)
            }
            var insertIndex = destination
            insertIndex -= moving.filter { $0 < destination }.count
            for (offset, page) in pages.enumerated() {
                document.insert(page, at: insertIndex + offset)
            }
        }
    }

    public func insertBlankPage(at index: Int) {
        let idx = min(max(index, 0), pageCount)
        performUndoable("Вставить пустую страницу") {
            self.document?.insert(PDFPage(), at: idx)
        }
    }

    /// Вставляет копии страниц из другого документа после `index`.
    public func insertPages(from source: PDFDocument, indexes: [Int], after index: Int) {
        let insertAt = min(max(index + 1, 0), pageCount)
        performUndoable("Вставить страницы") {
            var offset = 0
            for sourceIndex in indexes.sorted() {
                guard let page = source.page(at: sourceIndex),
                      let copy = page.copy() as? PDFPage else { continue }
                self.document?.insert(copy, at: insertAt + offset)
                offset += 1
            }
        }
    }

    public func insertImagePages(_ images: [NSImage], after index: Int) {
        let insertAt = min(max(index + 1, 0), pageCount)
        performUndoable("Вставить изображения") {
            var offset = 0
            for image in images {
                guard let page = PDFPage(image: image) else { continue }
                self.document?.insert(page, at: insertAt + offset)
                offset += 1
            }
        }
    }

    /// Создаёт новый документ из выбранных страниц (0-based).
    public func extractPages(_ indexes: [Int]) throws -> PDFDocument {
        guard let document else { throw DocumentError.noDocument }
        let newDoc = PDFDocument()
        for i in indexes.sorted() {
            guard let page = document.page(at: i), let copy = page.copy() as? PDFPage else { continue }
            newDoc.insert(copy, at: newDoc.pageCount)
        }
        return newDoc
    }

    public func page(at index: Int) -> PDFPage? {
        document?.page(at: index)
    }

    public func pageSizeDescription(at index: Int) -> String {
        guard let page = page(at: index) else { return "—" }
        let bounds = page.bounds(for: .mediaBox)
        let cmW = bounds.width / 72.0 * 2.54
        let cmH = bounds.height / 72.0 * 2.54
        return String(format: "%.1f × %.1f см", cmW, cmH)
    }
}

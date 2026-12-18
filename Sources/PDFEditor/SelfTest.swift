import AppKit
import PDFEditorCore

// Консольные режимы самопроверки: --sigtest <file>, --uitest <file>.

/// Автоматическая проверка UI панели миниатюр: поворот и перестановка страниц
/// должны менять миниатюры в таблице. Запуск:
///   PDFEditor --uitest path/to/file.pdf
enum SelfTest {
    /// Консольная проверка подписей: `PDFEditor --sigtest file.pdf`.
    static func runSignatureTestIfRequested() -> Bool {
        let args = CommandLine.arguments
        guard let idx = args.firstIndex(of: "--sigtest") else { return false }
        guard idx + 1 < args.count else {
            print("SIGTEST: не указан файл")
            exit(2)
        }
        let url = URL(fileURLWithPath: args[idx + 1])
        let sigs = SignatureVerifier.verify(url: url)
        let df = ISO8601DateFormatter()
        print("SIGTEST: \(url.lastPathComponent) — подписей: \(sigs.count)")
        for s in sigs {
            print("  [\(s.id)] status=\(s.status.rawValue) integrity=\(s.integrityValid) trusted=\(s.chainTrusted) signer=\(s.signerName ?? "—") org=\(s.signerOrganization ?? "—")")
            print("       issuer=\(s.issuerName ?? "—") serial=\(s.serialNumber ?? "—")")
            print("       signingTime=\(s.signingTime.map { df.string(from: $0) } ?? "—") cmsTime=\(s.cmsSigningTime.map { df.string(from: $0) } ?? "—")")
            print("       notBefore=\(s.certNotBefore.map { df.string(from: $0) } ?? "—") notAfter=\(s.certNotAfter.map { df.string(from: $0) } ?? "—")")
            print("       subFilter=\(s.subFilter ?? "—") filter=\(s.filter ?? "—") coversWholeFile=\(s.coversWholeFile) trailing=\(s.trailingByteCount) dss=\(s.trailingLooksLikeValidationData)")
            print("       byteRange=\(s.byteRange) reason=\(s.reason ?? "—") page=\(s.pageIndex.map { String($0 + 1) } ?? "—") bounds=\(s.pageBounds.map { "\($0)" } ?? "—")")
            if let e = s.integrityError { print("       integrityError=\(e)") }
            if let t = s.trustError { print("       trustError=\(t)") }
            for e in s.errors { print("       ERROR: \(e)") }
            for w in s.warnings { print("       WARN: \(w)") }
            print("       chain=\(s.certificateChain.map { $0.summary })")
        }
        return true
    }

    static func runIfRequested() {
        guard CommandLine.arguments.contains("--uitest") else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
            let ok = run()
            print(ok ? "UITEST: PASS" : "UITEST: FAIL")
            exit(ok ? 0 : 1)
        }
    }

    private static func spin(_ seconds: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    private static func findTable(in view: NSView) -> ThumbTableView? {
        if let table = view as? ThumbTableView { return table }
        for sub in view.subviews {
            if let found = findTable(in: sub) { return found }
        }
        return nil
    }

    private static func run() -> Bool {
        guard let doc = NSDocumentController.shared.documents.first as? PDFDocumentFile,
              let window = doc.windowControllers.first?.window,
              let content = window.contentView else {
            print("UITEST: нет окна документа")
            return false
        }
        guard let table = findTable(in: content) else {
            print("UITEST: таблица миниатюр не найдена")
            return false
        }
        let model = doc.model
        guard model.pageCount >= 3 else {
            print("UITEST: нужно минимум 3 страницы")
            return false
        }

        // Проверка вёрстки: панель страниц должна занимать почти всю высоту окна,
        // а не сжиматься из-за растянутого тулбара.
        let sidebar = table.enclosingScrollView ?? table
        let sidebarFrame = sidebar.convert(sidebar.bounds, to: nil)
        let contentHeight = content.bounds.height
        print("UITEST: contentHeight=\(contentHeight) sidebarFrame=\(sidebarFrame)")
        guard sidebarFrame.height > contentHeight * 0.6 else {
            print("UITEST: панель страниц слишком низкая — вёрстка сломана")
            return false
        }

        func image(at row: Int) -> NSImage? {
            (table.view(atColumn: 0, row: row, makeIfNecessary: true) as? ThumbCellView)?.image
        }

        model.selectedPageIndexes = [0]
        model.currentPageIndex = 0
        spin(0.25)

        guard let p0Before = image(at: 0), let p1Before = image(at: 1) else {
            print("UITEST: миниатюры не созданы")
            return false
        }
        let idP1 = ObjectIdentifier(p1Before)
        print("UITEST: page0 before rotate size=\(p0Before.size)")

        // 1. Поворот страницы 0 -> миниатюра должна стать альбомной.
        doc.rotateClockwise(nil)
        spin(0.4)
        guard let p0Rotated = image(at: 0) else {
            print("UITEST: нет строки 0 после поворота")
            return false
        }
        print("UITEST: page0 after rotate size=\(p0Rotated.size)")
        let rotated = p0Rotated.size.width > p0Rotated.size.height
        guard rotated else {
            print("UITEST: миниатюра не обновилась после поворота")
            return false
        }
        let rotatedID = ObjectIdentifier(p0Rotated)

        // 2. Перестановка: страница 0 вниз на одну позицию -> [1, 0, 2].
        model.movePages(IndexSet(integer: 0), to: 2)
        spin(0.4)
        guard let r0 = image(at: 0), let r1 = image(at: 1) else {
            print("UITEST: нет строк после перемещения")
            return false
        }
        let row0IsOldPage1 = ObjectIdentifier(r0) == idP1
        let row1IsRotatedPage0 = ObjectIdentifier(r1) == rotatedID
        print("UITEST: after move row0==oldPage1: \(row0IsOldPage1), row1==rotatedPage0: \(row1IsRotatedPage0)")
        return row0IsOldPage1 && row1IsRotatedPage0
    }
}

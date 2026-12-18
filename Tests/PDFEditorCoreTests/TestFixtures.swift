import Foundation
import AppKit
import PDFKit

enum TestFixtures {
    /// Генерирует PDF с заданным числом страниц; на каждой странице текст "Page N".
    static func makePDF(pageCount: Int) -> Data {
        let data = NSMutableData()
        var mediaBox = CGRect(x: 0, y: 0, width: 612, height: 792)
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            fatalError("Не удалось создать PDF-контекст")
        }
        for i in 0..<pageCount {
            context.beginPDFPage(nil)
            let text = "Page \(i)" as NSString
            text.draw(
                at: CGPoint(x: 50, y: 700),
                withAttributes: [
                    .font: NSFont.systemFont(ofSize: 24),
                    .foregroundColor: NSColor.black,
                ]
            )
            context.endPDFPage()
        }
        context.closePDF()
        return data as Data
    }

    static func pageText(_ document: PDFDocument, at index: Int) -> String {
        document.page(at: index)?.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }
}

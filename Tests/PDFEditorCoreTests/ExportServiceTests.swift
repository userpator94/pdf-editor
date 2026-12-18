import Foundation
import PDFKit
import PDFEditorCore

func testExportPNG() throws {
    let document = PDFDocument(data: TestFixtures.makePDF(pageCount: 3))!
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("PDFEditorTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

    let urls = try ExportService.exportPages(
        of: document,
        indexes: [0, 2],
        to: dir,
        format: .png,
        dpi: 72,
        jpegQuality: 0.85,
        baseName: "doc"
    )

    expectEqual(urls.count, 2)
    for url in urls {
        expect(url.pathExtension == "png")
        expect(FileManager.default.fileExists(atPath: url.path))
        expect(try! Data(contentsOf: url).count > 0)
    }
    try? FileManager.default.removeItem(at: dir)
}

func testExportJPEG() throws {
    let document = PDFDocument(data: TestFixtures.makePDF(pageCount: 1))!
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("PDFEditorTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

    let urls = try ExportService.exportPages(
        of: document,
        indexes: [0],
        to: dir,
        format: .jpeg,
        dpi: 150,
        jpegQuality: 0.8,
        baseName: "page"
    )

    expectEqual(urls.count, 1)
    expect(urls[0].pathExtension == "jpg")
    expect(FileManager.default.fileExists(atPath: urls[0].path))
    try? FileManager.default.removeItem(at: dir)
}

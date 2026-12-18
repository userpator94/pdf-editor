import Foundation
import PDFKit
import AppKit
import ImageIO
import UniformTypeIdentifiers

public enum ExportFormat: String, CaseIterable, Identifiable {
    case png
    case jpeg

    public var id: String { rawValue }
    public var fileExtension: String { rawValue == "png" ? "png" : "jpg" }
    public var utType: UTType { rawValue == "png" ? .png : .jpeg }
    public var displayName: String { rawValue == "png" ? "PNG" : "JPEG" }
}

public enum ExportError: Error, LocalizedError {
    case noDocument
    case cannotRender
    case cannotCreateFile(URL)

    public var errorDescription: String? {
        switch self {
        case .noDocument: return "Документ не открыт"
        case .cannotRender: return "Не удалось отрисовать страницу"
        case .cannotCreateFile(let url): return "Не удалось создать файл \(url.lastPathComponent)"
        }
    }
}

public enum ExportService {
    /// Экспортирует выбранные страницы в изображения.
    /// - Parameters:
    ///   - indexes: 0-based индексы страниц.
    ///   - dpi: разрешение (72/150/300).
    ///   - jpegQuality: качество JPEG в диапазоне 0...1.
    /// - Returns: URL созданных файлов.
    public static func exportPages(
        of document: PDFDocument,
        indexes: [Int],
        to directory: URL,
        format: ExportFormat,
        dpi: CGFloat,
        jpegQuality: CGFloat,
        baseName: String
    ) throws -> [URL] {
        var written: [URL] = []

        for pageIndex in indexes {
            guard let page = document.page(at: pageIndex) else { continue }

            let bounds = page.bounds(for: .mediaBox)
            let scale = dpi / 72.0
            let pixelWidth = max(1, Int((bounds.width * scale).rounded()))
            let pixelHeight = max(1, Int((bounds.height * scale).rounded()))

            let image = page.thumbnail(of: NSSize(width: pixelWidth, height: pixelHeight), for: .mediaBox)
            guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                throw ExportError.cannotRender
            }

            let pageNumber = pageIndex + 1
            let name = "\(baseName)_p\(String(format: "%03d", pageNumber)).\(format.fileExtension)"
            let url = directory.appendingPathComponent(name)

            guard let destination = CGImageDestinationCreateWithURL(url as CFURL, format.utType.identifier as CFString, 1, nil) else {
                throw ExportError.cannotCreateFile(url)
            }
            var options: [CFString: Any] = [:]
            if format == .jpeg {
                options[kCGImageDestinationLossyCompressionQuality] = max(0, min(1, jpegQuality))
            }
            CGImageDestinationAddImage(destination, cgImage, options as CFDictionary)
            guard CGImageDestinationFinalize(destination) else {
                throw ExportError.cannotCreateFile(url)
            }
            written.append(url)
        }
        return written
    }
}

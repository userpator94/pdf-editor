import SwiftUI
import AppKit
import PDFEditorCore

/// Общее представление статусов подписей для инспектора, статус-бара и бейджей на странице.
enum SignaturePresentation {
    static func color(_ status: SignatureStatus) -> Color {
        switch status {
        case .valid: return .green
        case .warning: return .orange
        case .invalid: return .red
        }
    }

    static func nsColor(_ status: SignatureStatus) -> NSColor {
        switch status {
        case .valid: return .systemGreen
        case .warning: return .systemOrange
        case .invalid: return .systemRed
        }
    }

    static func symbol(_ status: SignatureStatus) -> String {
        switch status {
        case .valid: return "checkmark.seal.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .invalid: return "xmark.seal.fill"
        }
    }

    static func title(_ status: SignatureStatus, modified: Bool) -> String {
        if modified { return "Документ изменён — подпись недействительна" }
        switch status {
        case .valid: return "Подпись действительна"
        case .warning: return "Подпись цела, есть замечания"
        case .invalid: return "Подпись недействительна"
        }
    }

    static func detailedTitle(_ status: SignatureStatus, modified: Bool) -> String {
        if modified { return "Документ изменён после подписания" }
        switch status {
        case .valid: return "Документ не изменялся после подписания"
        case .warning: return "Целостность подтверждена, но есть замечания"
        case .invalid: return "Подпись не соответствует документу"
        }
    }

    static func shortStatus(for model: DocumentModel) -> String? {
        guard let overall = model.overallSignatureStatus else { return nil }
        if model.signaturesModified { return "Подпись недействительна (документ изменён)" }
        switch overall {
        case .valid: return "Подпись действительна"
        case .warning: return "Подпись: есть замечания"
        case .invalid: return "Подпись недействительна"
        }
    }

    private static let dateTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter
    }()

    static func dateTime(_ date: Date) -> String { dateTimeFormatter.string(from: date) }
    static func date(_ date: Date) -> String { dateFormatter.string(from: date) }
}

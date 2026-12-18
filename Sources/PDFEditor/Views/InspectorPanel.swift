import SwiftUI
import PDFKit
import PDFEditorCore

struct InspectorPanel: View {
    @ObservedObject var model: DocumentModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                signaturesSection
                if model.pageCount == 0 {
                    Text("Документ пуст")
                        .foregroundStyle(.secondary)
                } else {
                    section("Страница") {
                        row("Номер", "\(model.currentPageIndex + 1) из \(model.pageCount)")
                        row("Размер", model.pageSizeDescription(at: model.currentPageIndex))
                        if let page = model.page(at: model.currentPageIndex) {
                            row("Поворот", "\(page.rotation)°")
                        }
                        row("Выделено", model.selectedPageIndexes.isEmpty ? "—" : "\(model.selectedPageIndexes.count)")
                    }
                    section("Действия") {
                        actionButton("Повернуть вправо", "rotate.right") { model.rotatePages(model.selectedOrCurrentIndexes, clockwise: true) }
                        actionButton("Повернуть влево", "rotate.left") { model.rotatePages(model.selectedOrCurrentIndexes, clockwise: false) }
                        actionButton("Дублировать", "doc.on.doc") { model.duplicatePages(model.selectedOrCurrentIndexes) }
                        actionButton("Удалить", "trash") { model.deletePages(model.selectedOrCurrentIndexes) }
                    }
                }
            }
            .padding(12)
        }
    }

    // MARK: - Подписи

    @ViewBuilder
    private var signaturesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("ПОДПИСИ")
                .font(.caption)
                .foregroundStyle(.secondary)

            if model.hasSignatures {
                if model.signaturesModified {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                        Text("Документ изменён после открытия. Сохранение сделает подпись недействительной.")
                            .font(.caption)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.red.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                }

                ForEach(model.signatures) { signature in
                    signatureCard(signature)
                }
            } else {
                Text("Цифровых подписей не найдено")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func signatureCard(_ signature: PDFSignatureInfo) -> some View {
        let effective = model.effectiveStatus(of: signature)
        let isSelected = model.selectedSignatureID == signature.id

        VStack(alignment: .leading, spacing: 6) {
            Button {
                if isSelected {
                    model.selectedSignatureID = nil
                } else {
                    model.selectedSignatureID = signature.id
                    if let page = signature.pageIndex, page >= 0, page < model.pageCount {
                        model.currentPageIndex = page
                    }
                }
            } label: {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: SignaturePresentation.symbol(effective))
                        .foregroundStyle(SignaturePresentation.color(effective))
                        .font(.title3)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(signature.signerName ?? "Подпись")
                            .font(.callout.weight(.semibold))
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(SignaturePresentation.title(effective, modified: model.signaturesModified))
                            .font(.caption)
                            .foregroundStyle(SignaturePresentation.color(effective))
                            .fixedSize(horizontal: false, vertical: true)
                        if let date = signature.timestamp ?? signature.cmsSigningTime ?? signature.signingTime {
                            Text(SignaturePresentation.dateTime(date))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 4)
                    Image(systemName: isSelected ? "chevron.up" : "chevron.down")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isSelected {
                signatureDetails(signature, effective: effective)
            }
        }
        .padding(8)
        .background(Color.secondary.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    @ViewBuilder
    private func signatureDetails(_ signature: PDFSignatureInfo, effective: SignatureStatus) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider()

            // Итог
            detail("Проверка подписи", SignaturePresentation.detailedTitle(effective, modified: model.signaturesModified))

            // Целостность
            detail("Целостность", signature.integrityValid
                   ? "Подпись верна, подписанные данные не изменены"
                   : (signature.integrityError ?? "Подпись недействительна"))

            // Доверие
            detail("Доверие сертификату", signature.chainTrusted
                   ? "Сертификат доверен системой macOS"
                   : "Сертификат не доверен: \(signature.trustError ?? "неизвестная причина")")
            if let evalDate = signature.trustEvaluationDate {
                detail("Проверка на дату", SignaturePresentation.dateTime(evalDate))
            }

            // Подписант
            if let name = signature.signerName {
                detail("Подписант (сертификат)", name)
            }
            if let org = signature.signerOrganization, org != signature.signerName {
                detail("Организация", org)
            }
            if let email = signature.signerEmail {
                detail("Email", email)
            }
            if let issuer = signature.issuerName {
                detail("Издатель сертификата", issuer)
            }
            if let serial = signature.serialNumber {
                detail("Серийный номер", serial)
            }
            if let notBefore = signature.certNotBefore, let notAfter = signature.certNotAfter {
                detail("Срок действия", "\(SignaturePresentation.date(notBefore)) — \(SignaturePresentation.date(notAfter))")
            }

            // Время и метаданные
            if let time = signature.signingTime {
                detail("Время подписания (/M)", SignaturePresentation.dateTime(time))
            }
            if let cmsTime = signature.cmsSigningTime {
                detail("Время в CMS", SignaturePresentation.dateTime(cmsTime))
            }
            detail("Метка времени", signature.timestamp.map { SignaturePresentation.dateTime($0) } ?? "нет (использовано время подписи)")
            if let reason = signature.reason {
                detail("Причина", reason)
            }
            if let location = signature.location {
                detail("Место", location)
            }
            if let contact = signature.contactInfo {
                detail("Контакт", contact)
            }

            // Покрытие
            detail("Покрытие подписи", coverageText(signature))

            // Формат
            if let subFilter = signature.subFilter {
                detail("Формат подписи", subFilter)
            }
            if let filter = signature.filter {
                detail("Обработчик", filter)
            }

            // Отзыв
            detail("Отзыв сертификата", "не проверялся (проверка выполняется без сети)")

            if !signature.warnings.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text("ЗАМЕЧАНИЯ")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    ForEach(Array(signature.warnings.enumerated()), id: \.offset) { _, warning in
                        HStack(alignment: .top, spacing: 4) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.caption2)
                                .foregroundStyle(.orange)
                            Text(warning)
                                .font(.caption)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }

            if !signature.errors.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text("ОШИБКИ")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    ForEach(Array(signature.errors.enumerated()), id: \.offset) { _, error in
                        HStack(alignment: .top, spacing: 4) {
                            Image(systemName: "xmark.octagon.fill")
                                .font(.caption2)
                                .foregroundStyle(.red)
                            Text(error)
                                .font(.caption)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }

            if let pageIndex = signature.pageIndex {
                detail("Страница подписи", "\(pageIndex + 1)")
            }

            if signature.certificateChain.count > 1 {
                VStack(alignment: .leading, spacing: 4) {
                    Text("ЦЕПОЧКА СЕРТИФИКАТОВ")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    ForEach(Array(signature.certificateChain.enumerated()), id: \.offset) { index, cert in
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(index + 1). \(cert.summary)")
                                .font(.caption)
                                .fixedSize(horizontal: false, vertical: true)
                            if let issuer = cert.issuer {
                                Text("издатель: \(issuer)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
        }
    }

    private func coverageText(_ signature: PDFSignatureInfo) -> String {
        let br = signature.byteRange
        guard br.count == 4 else { return "—" }
        var text: String
        if signature.coversWholeFile {
            text = "весь файл (\(signature.fileSize) байт)"
        } else {
            text = "диапазоны \(br[0])–\(br[0] + br[1]) и \(br[2])–\(br[2] + br[3]) из \(signature.fileSize) байт"
        }
        if signature.trailingByteCount > 0 {
            if signature.trailingLooksLikeValidationData {
                text += ". После подписания добавлены данные проверки (DSS), \(signature.trailingByteCount) байт — они не покрыты подписью, это нормально для PAdES-LTV"
            } else {
                text += ". После подписания добавлено \(signature.trailingByteCount) байт вне подписанного диапазона!"
            }
        }
        return text
    }

    private func detail(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.caption)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Страница / действия

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased())
                .font(.caption)
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 4) { content() }
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
        }
        .font(.callout)
    }

    private func actionButton(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Image(systemName: symbol).frame(width: 18)
                Text(title)
                Spacer()
            }
        }
        .buttonStyle(.borderless)
    }
}

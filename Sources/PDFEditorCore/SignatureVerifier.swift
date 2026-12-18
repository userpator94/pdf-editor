import Foundation
import PDFKit
import Security

// MARK: - Публичные типы

public enum SignatureStatus: String, Equatable {
    /// Подпись цела, сертификат доверен, сертификат был действителен на момент подписания.
    case valid
    /// Подпись цела, но есть замечания (недоверенный сертификат, истёк срок, изменения после подписания).
    case warning
    /// Подпись недействительна: содержимое изменено, CMS повреждена и т.п.
    case invalid
}

public struct SignatureCertificateInfo: Equatable {
    public let commonName: String?
    public let organization: String?
    public let issuer: String?
    public let notBefore: Date?
    public let notAfter: Date?
    public let summary: String
    public let serialNumber: String?
    public let email: String?
}

public struct PDFSignatureInfo: Identifiable {
    public let id: Int

    // Сырые данные подписи
    public let byteRange: [Int]
    public let fileSize: Int
    public let contentsLength: Int
    public let coversWholeFile: Bool
    public let trailingByteCount: Int
    public let trailingLooksLikeValidationData: Bool

    // Метаданные из словаря /Sig
    public let filter: String?
    public let subFilter: String?
    public let name: String?
    public let reason: String?
    public let location: String?
    public let contactInfo: String?
    public let signingTime: Date?
    public let cmsSigningTime: Date?
    public let timestamp: Date?

    // Подписант (из сертификата)
    public let signerName: String?
    public let signerOrganization: String?
    public let signerEmail: String?
    public let issuerName: String?
    public let serialNumber: String?
    public let certNotBefore: Date?
    public let certNotAfter: Date?

    // Результаты проверки
    public let integrityValid: Bool
    public let integrityError: String?
    public let chainTrusted: Bool
    public let trustEvaluationDate: Date?
    public let trustError: String?
    public let certificateChain: [SignatureCertificateInfo]

    public let status: SignatureStatus
    public let errors: [String]
    public let warnings: [String]

    // Привязка к странице (signature widget)
    public let pageIndex: Int?
    public let pageBounds: CGRect?
}

// MARK: - Верификатор

public enum SignatureVerifier {

    /// Проверяет все криптографические подписи PDF.
    /// - Parameters:
    ///   - documentData: исходные байты файла (до любых пересохранений PDFKit).
    ///   - pdfDocument: открытый PDFDocument — для привязки подписей к страницам.
    public static func verify(documentData: Data, pdfDocument: PDFDocument? = nil) -> [PDFSignatureInfo] {
        let rawSignatures = parseRawSignatures(from: documentData)
        guard !rawSignatures.isEmpty else { return [] }
        let widgets = signatureWidgets(in: pdfDocument)

        var result: [PDFSignatureInfo] = []
        for (index, raw) in rawSignatures.enumerated() {
            let pageIndex = index < widgets.count ? widgets[index].pageIndex : nil
            let pageBounds = index < widgets.count ? widgets[index].bounds : nil
            let info = verifyOne(raw, index: index, data: documentData, pageIndex: pageIndex, pageBounds: pageBounds)
            result.append(info)
        }
        return result
    }

    public static func verify(url: URL) -> [PDFSignatureInfo] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        let doc = PDFDocument(data: data)
        return verify(documentData: data, pdfDocument: doc)
    }

    // MARK: - Разбор сырых сигнатур

    struct RawSignature {
        let byteRange: [Int]
        let contents: Data
        let filter: String?
        let subFilter: String?
        let name: String?
        let reason: String?
        let location: String?
        let contactInfo: String?
        let signingTime: Date?
        let trailingByteCount: Int
        let trailingLooksLikeValidationData: Bool
    }

    static func parseRawSignatures(from data: Data) -> [RawSignature] {
        let bytes = [UInt8](data)
        let token = Data("/ByteRange".utf8)
        var results: [RawSignature] = []

        var searchRange = data.startIndex..<data.endIndex
        while let found = data.range(of: token, options: [], in: searchRange) {
            searchRange = found.upperBound..<data.endIndex
            let pos = found.lowerBound - data.startIndex
            guard let raw = parseSignature(at: pos, in: bytes, fileSize: bytes.count) else { continue }
            if !results.contains(where: { $0.byteRange == raw.byteRange && $0.contents == raw.contents }) {
                results.append(raw)
            }
        }
        return results
    }

    private static func parseSignature(at pos: Int, in bytes: [UInt8], fileSize: Int) -> RawSignature? {
        var i = pos + 10 // "/ByteRange"
        skipWS(bytes, &i)
        guard i < fileSize, bytes[i] == 0x5B else { return nil } // [
        i += 1
        var br: [Int] = []
        for _ in 0..<4 {
            skipWS(bytes, &i)
            guard let n = parseInt(bytes, &i) else { return nil }
            br.append(n)
        }
        skipWS(bytes, &i)
        guard i < fileSize, bytes[i] == 0x5D else { return nil } // ]

        guard br.count == 4, br[0] >= 0, br[1] > 0 else { return nil }
        let gapStart = br[0] + br[1]
        let gapEnd = br[2]
        guard gapEnd > gapStart, br[3] > 0, gapEnd + br[3] <= fileSize else { return nil }

        // Ищем /Contents и hex-строку перед разрывом ByteRange.
        let searchBack = max(0, gapStart - 8192)
        guard let contentsKey = findLast(Array("/Contents".utf8), in: bytes, range: searchBack..<gapStart) else { return nil }
        var j = contentsKey + 9
        skipWS(bytes, &j)
        guard j < fileSize, bytes[j] == 0x3C else { return nil } // <
        let hexStart = j + 1
        let closeLimit = min(fileSize, gapEnd + 64)
        guard let closePos = findFirst(Array(">".utf8), in: bytes, from: hexStart, to: closeLimit) else { return nil }

        var hexDigits: [UInt8] = []
        hexDigits.reserveCapacity(closePos - hexStart)
        for k in hexStart..<closePos {
            let b = bytes[k]
            if isWhitespace(b) { continue }
            guard isHexDigit(b) else { return nil }
            hexDigits.append(b)
        }
        guard hexDigits.count >= 2, hexDigits.count % 2 == 0 else { return nil }
        let contents = decodeHex(hexDigits)
        guard !contents.isEmpty else { return nil }

        // Метаданные: начало словаря подписи (…/Type/Sig/Filter/… до /ByteRange)
        // и хвост словаря после hex-строки /Contents.
        let preStart = max(0, pos - 1024)
        let pre = Array(bytes[preStart..<pos])
        let postEnd = min(fileSize, gapEnd + 4096)
        let post = Array(bytes[min(fileSize, gapEnd)..<postEnd])

        // Отсекаем всё до /Type ближайшего словаря подписи, чтобы не поймать
        // /Filter/FlateDecode предыдущего потока.
        let sigHead: [UInt8]
        if let typePos = findLast(Array("/Type".utf8), in: pre, range: 0..<pre.count) {
            sigHead = Array(pre[typePos...])
        } else {
            sigHead = pre
        }

        func name(_ key: String) -> String? {
            extractName(key, in: sigHead) ?? extractName(key, in: post) ?? extractName(key, in: pre)
        }
        func literal(_ key: String) -> String? {
            extractLiteral(key, in: sigHead) ?? extractLiteral(key, in: post) ?? extractLiteral(key, in: pre)
        }

        let filter = name("/Filter")
        let subFilter = name("/SubFilter")
        let reason = literal("/Reason")
        let location = literal("/Location")
        let contactInfo = literal("/ContactInfo")
        let nameValue = literal("/Name")
        let mValue = literal("/M")
        let signingTime = mValue.flatMap(parsePDFDate)

        let trailingCount = max(0, fileSize - (gapEnd + br[3]))
        var trailingLooksLikeValidationData = true
        if trailingCount > 0 {
            let tail = Array(bytes[(gapEnd + br[3])..<fileSize])
            let hasDSS = findFirst(Array("/DSS".utf8), in: tail, from: 0) != nil
                || findFirst(Array("/VRI".utf8), in: tail, from: 0) != nil
            trailingLooksLikeValidationData = hasDSS
        }

        return RawSignature(
            byteRange: br,
            contents: contents,
            filter: filter,
            subFilter: subFilter,
            name: nameValue,
            reason: reason,
            location: location,
            contactInfo: contactInfo,
            signingTime: signingTime,
            trailingByteCount: trailingCount,
            trailingLooksLikeValidationData: trailingLooksLikeValidationData
        )
    }

    // MARK: - Проверка одной подписи

    private static func verifyOne(
        _ raw: RawSignature,
        index: Int,
        data: Data,
        pageIndex: Int?,
        pageBounds: CGRect?
    ) -> PDFSignatureInfo {
        let fileSize = data.count
        let b = raw.byteRange

        var errors: [String] = []
        var warnings: [String] = []

        // Весь файл покрыт, если подпись начинается с нулевого байта и заканчивается концом файла
        // (разрыв между диапазонами — это hex-строка /Contents).
        let coversWholeFile = b[0] == 0 && b[1] > 0 && b[2] >= b[0] + b[1] && b[2] + b[3] == fileSize
        if raw.trailingByteCount > 0 {
            if raw.trailingLooksLikeValidationData {
                // Нормально для PAdES-LTV: после подписания добавлены данные проверки (DSS).
            } else {
                warnings.append("После подписания в файл добавлены данные вне подписанного диапазона (\(raw.trailingByteCount) байт)")
            }
        }

        // Подписанные байты
        let dataStart = data.startIndex
        let range1 = data[(dataStart + b[0])..<(dataStart + b[0] + b[1])]
        let range2 = data[(dataStart + b[2])..<(dataStart + b[2] + b[3])]
        var signedContent = Data()
        signedContent.reserveCapacity(b[1] + b[3])
        signedContent.append(range1)
        signedContent.append(range2)

        // CMS
        let cms = decodeAndVerifyCMS(contents: raw.contents, signedContent: signedContent)
        var integrityValid = cms.integrityValid
        var integrityError = cms.error
        if !integrityValid && integrityError == nil {
            integrityError = "Подпись недействительна"
        }
        if let e = integrityError {
            errors.append(cms.error ?? e)
        }

        // Сертификат подписанта и цепочка
        var signerName: String?
        var signerOrg: String?
        var signerEmail: String? = cms.signerEmail
        var issuerName: String?
        var serial: String?
        var notBefore: Date?
        var notAfter: Date?
        var chainInfo: [SignatureCertificateInfo] = []
        var chainTrusted = false
        var trustError: String?
        let evaluationDate = cms.timestamp ?? cms.cmsSigningTime ?? raw.signingTime ?? Date()

        if let signerCert = cms.signerCert {
            let signerInfo = certificateInfo(signerCert)
            signerName = signerInfo.commonName
            signerOrg = signerInfo.organization
            if signerEmail == nil { signerEmail = signerInfo.email }
            issuerName = signerInfo.issuer
            serial = signerInfo.serialNumber
            notBefore = signerInfo.notBefore
            notAfter = signerInfo.notAfter

            let trustResult = evaluateTrust(signerCert: signerCert, allCerts: cms.allCerts, date: evaluationDate)
            chainTrusted = trustResult.trusted
            trustError = trustResult.error
            chainInfo = trustResult.chain.map { certificateInfo($0) }
            if !chainTrusted {
                warnings.append("Сертификат подписанта не доверен: \(trustError ?? "неизвестная причина")")
            }
        } else {
            warnings.append("Не удалось получить сертификат подписанта")
            if integrityValid { integrityError = "Сертификат подписанта не найден" }
        }

        if let notAfter, notAfter < Date() {
            warnings.append("Срок действия сертификата истёк")
        }

        let status: SignatureStatus
        if !errors.isEmpty {
            status = .invalid
        } else if !warnings.isEmpty {
            status = .warning
        } else {
            status = .valid
        }

        return PDFSignatureInfo(
            id: index,
            byteRange: b,
            fileSize: fileSize,
            contentsLength: raw.contents.count,
            coversWholeFile: coversWholeFile,
            trailingByteCount: raw.trailingByteCount,
            trailingLooksLikeValidationData: raw.trailingLooksLikeValidationData,
            filter: raw.filter,
            subFilter: raw.subFilter,
            name: raw.name,
            reason: raw.reason,
            location: raw.location,
            contactInfo: raw.contactInfo,
            signingTime: raw.signingTime,
            cmsSigningTime: cms.cmsSigningTime,
            timestamp: cms.timestamp,
            signerName: signerName,
            signerOrganization: signerOrg,
            signerEmail: signerEmail,
            issuerName: issuerName,
            serialNumber: serial,
            certNotBefore: notBefore,
            certNotAfter: notAfter,
            integrityValid: integrityValid,
            integrityError: integrityError,
            chainTrusted: chainTrusted,
            trustEvaluationDate: evaluationDate,
            trustError: trustError,
            certificateChain: chainInfo,
            status: status,
            errors: errors,
            warnings: warnings,
            pageIndex: pageIndex,
            pageBounds: pageBounds
        )
    }

    // MARK: - CMS / Security

    private struct CMSResult {
        var integrityValid = false
        var error: String?
        var signerCert: SecCertificate?
        var allCerts: [SecCertificate] = []
        var signerEmail: String?
        var cmsSigningTime: Date?
        var timestamp: Date?
    }

    private static func decodeAndVerifyCMS(contents: Data, signedContent: Data) -> CMSResult {
        var result = CMSResult()

        var decoder: CMSDecoder?
        var status = CMSDecoderCreate(&decoder)
        guard status == errSecSuccess, let decoder else {
            result.error = "CMS: не удалось создать декодер (\(status))"
            return result
        }

        status = contents.withUnsafeBytes { buffer -> OSStatus in
            guard let base = buffer.baseAddress else { return errSecParam }
            return CMSDecoderUpdateMessage(decoder, base, contents.count)
        }
        guard status == errSecSuccess else {
            result.error = "CMS: повреждённые данные подписи (\(status))"
            return result
        }

        status = CMSDecoderSetDetachedContent(decoder, signedContent as CFData)
        guard status == errSecSuccess else {
            result.error = "CMS: не удалось передать подписанные данные (\(status))"
            return result
        }

        status = CMSDecoderFinalizeMessage(decoder)
        guard status == errSecSuccess else {
            result.error = "CMS: не удалось разобрать подпись (\(status))"
            return result
        }

        var numSigners = 0
        _ = CMSDecoderGetNumSigners(decoder, &numSigners)
        guard numSigners > 0 else {
            result.error = "CMS: в подписи нет подписантов"
            return result
        }

        let policy = SecPolicyCreateBasicX509()
        var signerStatus: CMSSignerStatus = .unsigned
        _ = CMSDecoderCopySignerStatus(decoder, 0, policy, false, &signerStatus, nil, nil)
        switch signerStatus {
        case .valid:
            result.integrityValid = true
        case .invalidSignature:
            result.error = "Подпись не соответствует содержимому документа (документ изменён после подписания)"
        case .needsDetachedContent:
            result.error = "Не удалось проверить подпись: не переданы подписанные данные"
        case .unsigned:
            result.error = "CMS не содержит подписи"
        case .invalidCert:
            result.error = "Ошибка сертификата подписанта"
        case .invalidIndex:
            result.error = "Некорректный индекс подписанта"
        @unknown default:
            result.error = "Неизвестный статус подписи (\(signerStatus.rawValue))"
        }

        var cert: SecCertificate?
        if CMSDecoderCopySignerCert(decoder, 0, &cert) == errSecSuccess {
            result.signerCert = cert
        }
        var certsArray: CFArray?
        if CMSDecoderCopyAllCerts(decoder, &certsArray) == errSecSuccess,
           let arr = certsArray as? [SecCertificate] {
            result.allCerts = arr
        }
        var email: CFString?
        if CMSDecoderCopySignerEmailAddress(decoder, 0, &email) == errSecSuccess {
            result.signerEmail = email as String?
        }
        var absTime: CFAbsoluteTime = 0
        if CMSDecoderCopySignerSigningTime(decoder, 0, &absTime) == errSecSuccess {
            result.cmsSigningTime = Date(timeIntervalSinceReferenceDate: absTime)
        }
        absTime = 0
        if CMSDecoderCopySignerTimestamp(decoder, 0, &absTime) == errSecSuccess {
            result.timestamp = Date(timeIntervalSinceReferenceDate: absTime)
        }
        return result
    }

    private static func evaluateTrust(
        signerCert: SecCertificate,
        allCerts: [SecCertificate],
        date: Date
    ) -> (trusted: Bool, error: String?, chain: [SecCertificate]) {
        var chainCerts: [SecCertificate] = [signerCert]
        let signerData = SecCertificateCopyData(signerCert) as Data
        for cert in allCerts {
            let d = SecCertificateCopyData(cert) as Data
            if d == signerData { continue }
            if chainCerts.contains(where: { (SecCertificateCopyData($0) as Data) == d }) { continue }
            chainCerts.append(cert)
        }

        var trust: SecTrust?
        let policy = SecPolicyCreateBasicX509()
        let createStatus = SecTrustCreateWithCertificates(chainCerts as CFArray, policy, &trust)
        guard createStatus == errSecSuccess, let trust else {
            return (false, "Не удалось создать цепочку доверия (\(createStatus))", chainCerts)
        }
        _ = SecTrustSetVerifyDate(trust, date as CFDate)
        _ = SecTrustSetNetworkFetchAllowed(trust, false)

        var cfError: CFError?
        let ok = SecTrustEvaluateWithError(trust, &cfError)
        let evaluatedChain = (SecTrustCopyCertificateChain(trust) as? [SecCertificate]) ?? chainCerts
        if ok {
            return (true, nil, evaluatedChain)
        }
        let message = (cfError as Error?)?.localizedDescription ?? "Сертификат не доверен"
        return (false, message, evaluatedChain)
    }

    private static func certificateInfo(_ cert: SecCertificate) -> SignatureCertificateInfo {
        let summary = (SecCertificateCopySubjectSummary(cert) as String?) ?? "Сертификат"
        var commonName: String? = summary
        var organization: String?
        var issuer: String?
        var notBefore: Date?
        var notAfter: Date?
        var serial: String?
        var email: String?

        var emails: CFArray?
        if SecCertificateCopyEmailAddresses(cert, &emails) == errSecSuccess,
           let list = emails as? [String], let first = list.first {
            email = first
        }
        if let serialData = SecCertificateCopySerialNumberData(cert, nil) {
            serial = (serialData as Data).map { String(format: "%02X", $0) }.joined()
        }

        if let values = SecCertificateCopyValues(cert, nil, nil) as NSDictionary? {
            func entry(_ key: CFString) -> NSDictionary? {
                values[key] as? NSDictionary
            }
            func dateValue(_ key: CFString) -> Date? {
                guard let number = entry(key)?[kSecPropertyKeyValue] as? NSNumber else { return nil }
                return Date(timeIntervalSinceReferenceDate: number.doubleValue)
            }
            func components(_ key: CFString) -> [String: String] {
                var out: [String: String] = [:]
                if let array = entry(key)?[kSecPropertyKeyValue] as? [[String: Any]] {
                    for item in array {
                        if let label = item[kSecPropertyKeyLabel as String] as? String,
                           let value = item[kSecPropertyKeyValue as String] as? String {
                            out[label] = value
                        }
                    }
                }
                return out
            }

            notBefore = dateValue(kSecOIDX509V1ValidityNotBefore)
            notAfter = dateValue(kSecOIDX509V1ValidityNotAfter)

            let subject = components(kSecOIDX509V1SubjectName)
            commonName = subject["2.5.4.3"] ?? commonName
            organization = subject["2.5.4.10"] ?? subject["2.5.4.11"]

            let issuerComponents = components(kSecOIDX509V1IssuerName)
            let parts = [issuerComponents["2.5.4.3"], issuerComponents["2.5.4.10"]].compactMap { $0 }
            if !parts.isEmpty {
                issuer = parts.joined(separator: ", ")
            }
        }

        return SignatureCertificateInfo(
            commonName: commonName,
            organization: organization,
            issuer: issuer,
            notBefore: notBefore,
            notAfter: notAfter,
            summary: summary,
            serialNumber: serial,
            email: email
        )
    }

    // MARK: - Signature widgets

    private static func signatureWidgets(in document: PDFDocument?) -> [(pageIndex: Int, bounds: CGRect)] {
        guard let document else { return [] }
        var result: [(Int, CGRect)] = []
        for pageIndex in 0..<document.pageCount {
            guard let page = document.page(at: pageIndex) else { continue }
            for annotation in page.annotations where annotation.widgetFieldType == .signature {
                result.append((pageIndex, annotation.bounds))
            }
        }
        return result
    }

    // MARK: - Низкоуровневые помощники разбора

    private static func isWhitespace(_ b: UInt8) -> Bool {
        b == 0x00 || b == 0x09 || b == 0x0A || b == 0x0C || b == 0x0D || b == 0x20
    }

    private static func isDelimiter(_ b: UInt8) -> Bool {
        isWhitespace(b) || b == 0x2F || b == 0x28 || b == 0x29 || b == 0x3C || b == 0x3E
            || b == 0x5B || b == 0x5D || b == 0x7B || b == 0x7D || b == 0x25
    }

    private static func isHexDigit(_ b: UInt8) -> Bool {
        (b >= 0x30 && b <= 0x39) || (b >= 0x41 && b <= 0x46) || (b >= 0x61 && b <= 0x66)
    }

    private static func hexValue(_ b: UInt8) -> UInt8 {
        switch b {
        case 0x30...0x39: return b - 0x30
        case 0x41...0x46: return b - 0x41 + 10
        case 0x61...0x66: return b - 0x61 + 10
        default: return 0
        }
    }

    private static func decodeHex(_ digits: [UInt8]) -> Data {
        var out = Data(capacity: digits.count / 2)
        var i = 0
        while i + 1 < digits.count {
            out.append((hexValue(digits[i]) << 4) | hexValue(digits[i + 1]))
            i += 2
        }
        return out
    }

    private static func skipWS(_ bytes: [UInt8], _ i: inout Int) {
        while i < bytes.count && isWhitespace(bytes[i]) { i += 1 }
    }

    private static func parseInt(_ bytes: [UInt8], _ i: inout Int) -> Int? {
        var value = 0
        var count = 0
        while i < bytes.count {
            let b = bytes[i]
            if b >= 0x30 && b <= 0x39 {
                value = value * 10 + Int(b - 0x30)
                count += 1
                i += 1
            } else {
                break
            }
        }
        return count > 0 ? value : nil
    }

    private static func findFirst(_ pattern: [UInt8], in bytes: [UInt8], from: Int, to: Int? = nil) -> Int? {
        let limit = to ?? bytes.count
        guard !pattern.isEmpty, limit - from >= pattern.count else { return nil }
        var i = from
        let last = limit - pattern.count
        while i <= last {
            if bytes[i] == pattern[0] {
                var match = true
                for k in 1..<pattern.count where bytes[i + k] != pattern[k] {
                    match = false
                    break
                }
                if match { return i }
            }
            i += 1
        }
        return nil
    }

    private static func findLast(_ pattern: [UInt8], in bytes: [UInt8], range: Range<Int>) -> Int? {
        guard !pattern.isEmpty, range.count >= pattern.count else { return nil }
        var i = range.upperBound - pattern.count
        while i >= range.lowerBound {
            if bytes[i] == pattern[0] {
                var match = true
                for k in 1..<pattern.count where bytes[i + k] != pattern[k] {
                    match = false
                    break
                }
                if match { return i }
            }
            i -= 1
        }
        return nil
    }

    private static func extractName(_ key: String, in bytes: [UInt8]) -> String? {
        let token = Array(key.utf8)
        var searchFrom = 0
        while let pos = findFirst(token, in: bytes, from: searchFrom) {
            searchFrom = pos + token.count
            var i = pos + token.count
            skipWS(bytes, &i)
            guard i < bytes.count, bytes[i] == 0x2F else { continue } // /
            i += 1
            let start = i
            while i < bytes.count && !isDelimiter(bytes[i]) { i += 1 }
            guard i > start else { continue }
            if let value = String(bytes: bytes[start..<i], encoding: .isoLatin1) {
                return value
            }
        }
        return nil
    }

    private static func extractLiteral(_ key: String, in bytes: [UInt8]) -> String? {
        let token = Array(key.utf8)
        var searchFrom = 0
        while let pos = findFirst(token, in: bytes, from: searchFrom) {
            searchFrom = pos + token.count
            var i = pos + token.count
            skipWS(bytes, &i)
            guard i < bytes.count, bytes[i] == 0x28 else { continue } // (
            if let value = parseLiteral(in: bytes, start: i + 1) {
                return value
            }
        }
        return nil
    }

    private static func parseLiteral(in bytes: [UInt8], start: Int) -> String? {
        var i = start
        var depth = 1
        var out: [UInt8] = []
        while i < bytes.count && depth > 0 {
            let b = bytes[i]
            if b == 0x5C { // backslash
                i += 1
                guard i < bytes.count else { break }
                let n = bytes[i]
                switch n {
                case 0x6E: out.append(0x0A)
                case 0x72: out.append(0x0D)
                case 0x74: out.append(0x09)
                case 0x62: out.append(0x08)
                case 0x66: out.append(0x0C)
                case 0x28, 0x29, 0x5C: out.append(n)
                case 0x0D:
                    if i + 1 < bytes.count && bytes[i + 1] == 0x0A { i += 1 }
                case 0x0A:
                    break
                default:
                    if n >= 0x30 && n <= 0x37 {
                        var value = Int(n - 0x30)
                        var count = 0
                        while count < 2, i + 1 < bytes.count, bytes[i + 1] >= 0x30, bytes[i + 1] <= 0x37 {
                            i += 1
                            value = value * 8 + Int(bytes[i] - 0x30)
                            count += 1
                        }
                        out.append(UInt8(value & 0xFF))
                    } else {
                        out.append(n)
                    }
                }
                i += 1
                continue
            }
            if b == 0x28 {
                depth += 1
                out.append(b)
                i += 1
                continue
            }
            if b == 0x29 {
                depth -= 1
                if depth > 0 { out.append(b) }
                i += 1
                continue
            }
            out.append(b)
            i += 1
        }
        guard depth == 0 else { return nil }
        if out.count >= 2, out[0] == 0xFE, out[1] == 0xFF {
            return String(data: Data(out.dropFirst(2)), encoding: .utf16BigEndian)
        }
        return String(bytes: out, encoding: .isoLatin1)
    }

    /// Разбирает PDF-дату вида `D:20260505023227-07'00'`.
    static func parsePDFDate(_ raw: String) -> Date? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.hasPrefix("D:") { s.removeFirst(2) }
        let scalars = Array(s.unicodeScalars)

        func readInt(_ count: Int, _ idx: inout Int) -> Int? {
            guard idx + count <= scalars.count else { return nil }
            var value = 0
            for k in 0..<count {
                let c = scalars[idx + k]
                guard c.value >= 48, c.value <= 57 else { return nil }
                value = value * 10 + Int(c.value - 48)
            }
            idx += count
            return value
        }

        var idx = 0
        guard let year = readInt(4, &idx) else { return nil }
        let month = readInt(2, &idx) ?? 1
        let day = readInt(2, &idx) ?? 1
        let hour = readInt(2, &idx) ?? 0
        let minute = readInt(2, &idx) ?? 0
        let second = readInt(2, &idx) ?? 0

        var timeZone = TimeZone(secondsFromGMT: 0)!
        if idx < scalars.count {
            let c = scalars[idx]
            if c == "+" || c == "-" {
                idx += 1
                let oh = readInt(2, &idx) ?? 0
                if idx < scalars.count, scalars[idx] == "'" { idx += 1 }
                let om = readInt(2, &idx) ?? 0
                let sign = c == "-" ? -1 : 1
                if let tz = TimeZone(secondsFromGMT: sign * (oh * 3600 + om * 60)) {
                    timeZone = tz
                }
            } else if c == "Z" || c == "z" {
                timeZone = TimeZone(secondsFromGMT: 0)!
            }
        }

        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        components.minute = minute
        components.second = second
        components.timeZone = timeZone
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar.date(from: components)
    }
}

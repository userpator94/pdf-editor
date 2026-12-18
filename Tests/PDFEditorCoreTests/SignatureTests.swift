import Foundation
import PDFEditorCore

/// Собирает минимальный PDF-подобный файл с словарём /Sig и фиктивным /Contents.
private func makeSyntheticSignaturePDF() -> Data {
    let prefixTemplate = "<< /Type /Sig /Filter /Adobe.PPKLite /SubFilter /adbe.pkcs7.detached /ByteRange [0 0000000000 0000000000 0000000000] /Contents "
    let gap = "<00112233445566778899AABBCCDDEEFF>"
    let suffix = "\n/M (D:20260505023227-07'00') /Reason (Test signature) >>"

    let gapStart = prefixTemplate.utf8.count
    let gapEnd = gapStart + gap.utf8.count
    let suffixLength = suffix.utf8.count
    let placeholder = "[0 0000000000 0000000000 0000000000]"
    let numbers = String(format: "[0 %010d %010d %010d]", gapStart, gapEnd, suffixLength)
    precondition(numbers.utf8.count == placeholder.utf8.count)
    let prefix = prefixTemplate.replacingOccurrences(of: placeholder, with: numbers)

    var data = Data(prefix.utf8)
    data.append(Data(gap.utf8))
    data.append(Data(suffix.utf8))
    return data
}

func testSyntheticSignatureMetadata() {
    let data = makeSyntheticSignaturePDF()
    let signatures = SignatureVerifier.verify(documentData: data)
    expectEqual(signatures.count, 1, "найдена одна подпись")
    guard let sig = signatures.first else { return }

    expectEqual(sig.filter, "Adobe.PPKLite")
    expectEqual(sig.subFilter, "adbe.pkcs7.detached")
    expectEqual(sig.reason, "Test signature")
    expectEqual(sig.contentsLength, 16)
    expectEqual(sig.byteRange.count, 4)
    expect(sig.byteRange[0] == 0 && sig.byteRange[1] > 0 && sig.byteRange[3] > 0, "диапазоны ByteRange разобраны")
    expect(sig.coversWholeFile, "фикстура покрывает весь файл")
    expectEqual(sig.pageIndex == nil, true, "без PDFDocument привязки к странице нет")

    // 2026-05-05 02:32:27 -07:00 == 2026-05-05 09:32:27 UTC
    let expected = ISO8601DateFormatter().date(from: "2026-05-05T09:32:27Z")
    expect(sig.signingTime == expected, "дата /M разобрана с часовым поясом")
}

func testSyntheticSignatureInvalidCMS() {
    let data = makeSyntheticSignaturePDF()
    let signatures = SignatureVerifier.verify(documentData: data)
    guard let sig = signatures.first else { expect(false, "подпись не найдена"); return }
    expect(!sig.integrityValid, "фиктивная CMS не проходит проверку целостности")
    expectEqual(sig.status, .invalid)
    expect(!sig.errors.isEmpty, "есть описание ошибки")
    expect(sig.trustEvaluationDate != nil, "дата проверки определена")
}

func testNoSignaturesInPlainPDF() {
    let data = TestFixtures.makePDF(pageCount: 2)
    let signatures = SignatureVerifier.verify(documentData: data)
    expectEqual(signatures.count, 0, "в обычном PDF подписей нет")
}

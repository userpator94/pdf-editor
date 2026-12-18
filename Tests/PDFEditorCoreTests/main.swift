import Foundation

func runAllTests() throws {
    // PageRange
    testBasicRanges()
    testSinglePage()
    testReversedRange()
    testDeduplicates()
    testWhitespaceTolerated()
    testEmptyThrows()
    testInvalidThrows()
    testOutOfBoundsThrows()
    testZeroBased()

    // DocumentModel
    testLoadPageCount()
    testRotatePage()
    testDeletePages()
    testDuplicatePages()
    testMovePage()
    testMovePageDownAndUp()
    testInsertPagesFromSource()
    testInsertBlankPage()
    try testExtractPages()
    testUndoRedoDelete()
    try testDataRoundtrip()
    testRevisionIncrementsOnChanges()
    testSelectedOrCurrent()

    // ExportService
    try testExportPNG()
    try testExportJPEG()

    // SignatureVerifier
    testSyntheticSignatureMetadata()
    testSyntheticSignatureInvalidCMS()
    testNoSignaturesInPlainPDF()
}

do {
    try runAllTests()
} catch {
    testFailureCount += 1
    print("✗ FAIL: необработанная ошибка — \(error)")
}

print("----------------------------------------")
print("Пройдено: \(testPassCount), Ошибок: \(testFailureCount)")
if testFailureCount > 0 {
    exit(1)
}

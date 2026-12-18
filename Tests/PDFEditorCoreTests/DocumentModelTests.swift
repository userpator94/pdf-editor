import Foundation
import PDFKit
import PDFEditorCore

private func makeModel(pageCount: Int) -> DocumentModel {
    let model = DocumentModel()
    model.load(data: TestFixtures.makePDF(pageCount: pageCount))
    return model
}

func testLoadPageCount() {
    let model = makeModel(pageCount: 3)
    expectEqual(model.pageCount, 3)
}

func testRotatePage() {
    let model = makeModel(pageCount: 3)
    model.rotatePages([0], clockwise: true)
    expect(model.page(at: 0)?.rotation == 90, "поворот по часовой")
    model.rotatePages([0], clockwise: false)
    expect(model.page(at: 0)?.rotation == 0, "поворот обратно")
}

func testDeletePages() {
    let model = makeModel(pageCount: 5)
    model.deletePages([1, 3])
    expectEqual(model.pageCount, 3)
}

func testDuplicatePages() {
    let model = makeModel(pageCount: 3)
    model.duplicatePages([0])
    expectEqual(model.pageCount, 4)
    expect(TestFixtures.pageText(model.document!, at: 1) == TestFixtures.pageText(model.document!, at: 0),
           "копия совпадает с оригиналом")
}

func testMovePage() {
    let model = makeModel(pageCount: 3)
    let original = model.page(at: 0)
    model.movePages(IndexSet(integer: 0), to: 2)
    expectEqual(model.pageCount, 3)
    expect(model.page(at: 1) === original, "перемещённая страница — тот же объект")
}

func testMovePageDownAndUp() {
    let model = makeModel(pageCount: 3)
    let first = model.page(at: 0)
    // Вниз на одну позицию (drop после следующей страницы).
    model.movePages(IndexSet(integer: 0), to: 2)
    expect(model.page(at: 1) === first, "страница 0 опустилась на индекс 1")
    // Вверх обратно.
    model.movePages(IndexSet(integer: 1), to: 0)
    expect(model.page(at: 0) === first, "страница 0 вернулась на индекс 0")
}

func testInsertPagesFromSource() {
    let model = makeModel(pageCount: 2)
    let source = PDFDocument(data: TestFixtures.makePDF(pageCount: 2))!
    model.insertPages(from: source, indexes: [0, 1], after: 0)
    expectEqual(model.pageCount, 4)
    expect(TestFixtures.pageText(model.document!, at: 1) == TestFixtures.pageText(source, at: 0),
           "вставленная страница совпадает с исходной")
}

func testInsertBlankPage() {
    let model = makeModel(pageCount: 2)
    model.insertBlankPage(at: 1)
    expectEqual(model.pageCount, 3)
}

func testExtractPages() throws {
    let model = makeModel(pageCount: 4)
    let extracted = try model.extractPages([0, 2])
    expectEqual(extracted.pageCount, 2)
    expect(TestFixtures.pageText(extracted, at: 0) == TestFixtures.pageText(model.document!, at: 0))
    expect(TestFixtures.pageText(extracted, at: 1) == TestFixtures.pageText(model.document!, at: 2))
}

func testUndoRedoDelete() {
    let model = makeModel(pageCount: 4)
    model.deletePages([0])
    expectEqual(model.pageCount, 3)
    expect(model.undoManager.canUndo)

    model.undoManager.undo()
    expectEqual(model.pageCount, 4)

    expect(model.undoManager.canRedo)
    model.undoManager.redo()
    expectEqual(model.pageCount, 3)
}

func testDataRoundtrip() throws {
    let model = makeModel(pageCount: 3)
    model.rotatePages([1], clockwise: true)
    let data = try model.data()
    let reloaded = PDFDocument(data: data)!
    expectEqual(reloaded.pageCount, 3)
}

func testRevisionIncrementsOnChanges() {
    let model = makeModel(pageCount: 3)
    let r0 = model.revision
    model.rotatePages([0], clockwise: true)
    expect(model.revision > r0, "revision растёт после поворота")
    let r1 = model.revision
    model.undoManager.undo()
    expect(model.revision > r1, "revision растёт после Undo")
    let r2 = model.revision
    model.undoManager.redo()
    expect(model.revision > r2, "revision растёт после Redo")
    let r3 = model.revision
    model.deletePages([0])
    expect(model.revision > r3, "revision растёт после удаления")
}

func testSelectedOrCurrent() {
    let model = makeModel(pageCount: 5)
    expectEqual(model.selectedOrCurrentIndexes, [0])
    model.selectedPageIndexes = [2, 4]
    expectEqual(model.selectedOrCurrentIndexes, [2, 4])
}

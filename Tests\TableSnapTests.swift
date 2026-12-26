import XCTest
@testable import TableSnap

final class TableSnapTests: XCTestCase {

    func testVisionTableParserReconstructsRowsAndColumns() {
        let boxes: [RecognizedTextBox] = [
            // Row 1 (Headers)
            RecognizedTextBox(text: "Item", rect: CGRect(x: 0.05, y: 0.10, width: 0.20, height: 0.04)),
            RecognizedTextBox(text: "Qty", rect: CGRect(x: 0.45, y: 0.102, width: 0.10, height: 0.04)),
            RecognizedTextBox(text: "Price", rect: CGRect(x: 0.72, y: 0.099, width: 0.18, height: 0.04)),
            // Row 2
            RecognizedTextBox(text: "Chair", rect: CGRect(x: 0.05, y: 0.22, width: 0.20, height: 0.04)),
            RecognizedTextBox(text: "4", rect: CGRect(x: 0.46, y: 0.222, width: 0.05, height: 0.04)),
            RecognizedTextBox(text: "$120.00", rect: CGRect(x: 0.72, y: 0.221, width: 0.18, height: 0.04)),
            // Row 3
            RecognizedTextBox(text: "Desk", rect: CGRect(x: 0.05, y: 0.34, width: 0.20, height: 0.04)),
            RecognizedTextBox(text: "2", rect: CGRect(x: 0.46, y: 0.341, width: 0.05, height: 0.04)),
            RecognizedTextBox(text: "$350.00", rect: CGRect(x: 0.72, y: 0.340, width: 0.18, height: 0.04))
        ]

        let grid = VisionTableParser.parseBoxes(boxes)
        XCTAssertEqual(grid.rowCount, 3)
        XCTAssertEqual(grid.columnCount, 3)
        XCTAssertEqual(grid.rows[0], ["Item", "Qty", "Price"])
        XCTAssertEqual(grid.rows[1], ["Chair", "4", "$120.00"])
        XCTAssertEqual(grid.rows[2], ["Desk", "2", "$350.00"])
    }

    func testTableGridNumericSumAndColumnLetters() {
        var grid = TableGrid(hasHeaderRow: true, rows: [
            ["Product", "Amount"],
            ["A", "$1,200.50"],
            ["B", "$300.25"]
        ])
        let sum = grid.numericSum(forColumn: 1)
        XCTAssertNotNil(sum)
        XCTAssertEqual(sum ?? 0, 1500.75, accuracy: 0.001)

        XCTAssertEqual(TableGrid.columnLetter(0), "A")
        XCTAssertEqual(TableGrid.columnLetter(25), "Z")
        XCTAssertEqual(TableGrid.columnLetter(26), "AA")

        grid.addRow()
        XCTAssertEqual(grid.rowCount, 4)
        grid.addColumn()
        XCTAssertEqual(grid.columnCount, 3)
    }

    func testCSVAndMarkdownExportEscaping() {
        let grid = TableGrid(hasHeaderRow: true, rows: [
            ["Name", "Notes"],
            ["Desk, 60\"", "Line 1"]
        ])
        let csv = ExportService.csvString(from: grid)
        XCTAssertTrue(csv.contains("\"Desk, 60\"\"\""))

        let md = ExportService.markdownTable(from: grid)
        XCTAssertTrue(md.contains("| Name | Notes |"))
        XCTAssertTrue(md.contains("| --- | --- |"))
    }

    func testNativeXLSXProducesValidZipArchive() {
        let grid = TableGrid(hasHeaderRow: true, rows: [
            ["Item", "Qty", "Total"],
            ["Pen", "10", "25.50"]
        ])
        let data = ExportService.xlsxData(from: grid, sheetName: "Invoice 2026")
        // Verify PK\x03\x04 local file header magic bytes
        XCTAssertGreaterThan(data.count, 400)
        XCTAssertEqual(data[0], 0x50) // 'P'
        XCTAssertEqual(data[1], 0x4B) // 'K'
        XCTAssertEqual(data[2], 0x03)
        XCTAssertEqual(data[3], 0x04)

        let rawString = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(rawString.contains("xl/worksheets/sheet1.xml"))
        XCTAssertTrue(rawString.contains("[Content_Types].xml"))
        XCTAssertTrue(rawString.contains("Pen"))
    }

    func testStyledPDFExportProducesValidPDF() {
        let doc = ScanDocument(
            title: "Q4 Quote",
            mode: .table,
            grid: TableGrid(hasHeaderRow: true, rows: [
                ["Item", "Qty", "Total"],
                ["Chair", "4", "$480.00"],
                ["Desk", "2", "$700.00"]
            ])
        )
        let data = ExportService.pdfData(for: doc)
        XCTAssertGreaterThan(data.count, 500)
        let header = String(decoding: data.prefix(5), as: UTF8.self)
        XCTAssertEqual(header, "%PDF-")
    }
}

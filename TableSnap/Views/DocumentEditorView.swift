import SwiftUI

struct DocumentEditorView: View {
    @EnvironmentObject private var store: DocumentStore
    @State var document: ScanDocument

    @State private var selectedRow: Int?
    @State private var selectedCol: Int?
    @State private var showExportSheet = false
    @State private var showSourceImage = false
    @State private var toastMessage: String?
    @State private var toastIcon = "checkmark.circle.fill"
    @FocusState private var cellFieldFocused: Bool

    private let cellWidth: CGFloat = 124
    private let cellHeight: CGFloat = 44
    private let rowHeaderWidth: CGFloat = 36

    var body: some View {
        VStack(spacing: 0) {
            statsBar

            if document.mode == .table {
                tableEditorArea
                if let r = selectedRow, let c = selectedCol {
                    cellEditorCard(row: r, col: c)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
                tableToolbar
            } else {
                textEditorArea
                textToolbar
            }
        }
        .background(Color.canvas.ignoresSafeArea())
        .animation(.spring(response: 0.3, dampingFraction: 0.85), value: selectedRow != nil)
        .navigationTitle($document.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    store.update(document)
                    showExportSheet = true
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "square.and.arrow.up").font(.footnote.weight(.bold))
                        Text(String(localized: "editor.export", defaultValue: "Export"))
                    }
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 13)
                    .frame(height: 32)
                    .background(Color.brand, in: Capsule())
                    .shadow(color: Color.brand.opacity(0.3), radius: 6, y: 3)
                }
                .accessibilityIdentifier("exportButton")
            }
        }
        .onAppear {
            if document.mode == .table, selectedRow == nil {
                selectedRow = document.grid.hasHeaderRow && document.grid.rowCount > 1 ? 1 : 0
                selectedCol = 0
            }
        }
        .onDisappear { store.update(document) }
        .sheet(isPresented: $showExportSheet) {
            ExportSheetView(document: document)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(28)
        }
        .sheet(isPresented: $showSourceImage) { sourceImageSheet }
        .overlay(alignment: .top) {
            if let toastMessage {
                ToastView(message: toastMessage, systemImage: toastIcon)
                    .padding(.top, 8)
            }
        }
    }

    // MARK: - Stats

    private var statsBar: some View {
        HStack(spacing: 8) {
            Tag(text: document.engine.badgeTitle, systemImage: document.engine == .cloudAI ? "sparkles" : "bolt.fill")

            if document.mode == .table {
                Tag(text: "\(document.grid.rowCount) × \(document.grid.columnCount)")
                if let col = selectedCol, let sum = document.grid.numericSum(forColumn: col) {
                    Tag(text: "Σ \(TableGrid.columnLetter(col)) = \(formatSum(sum))", highlighted: true)
                        .transition(.scale.combined(with: .opacity))
                }
            } else {
                Tag(text: "\(wordCount) words")
            }

            Spacer(minLength: 4)

            modeToggle
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 10)
        .animation(.easeInOut(duration: 0.2), value: selectedCol)
    }

    private var modeToggle: some View {
        HStack(spacing: 0) {
            modeButton(.table, icon: "tablecells")
            modeButton(.text, icon: "text.alignleft")
        }
        .padding(2)
        .background(Color.fillMuted, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    private func modeButton(_ mode: ScanMode, icon: String) -> some View {
        let isOn = document.mode == mode
        return Button {
            withAnimation(.easeInOut(duration: 0.2)) {
                if mode == .text && document.extractedText.isEmpty {
                    document.extractedText = document.grid.normalizedRows.map { $0.joined(separator: "  ") }.joined(separator: "\n")
                }
                document.mode = mode
            }
            Haptics.select()
        } label: {
            Image(systemName: icon)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(isOn ? Color.brand : Color.inkSecondary)
                .frame(width: 36, height: 26)
                .background {
                    if isOn {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color.surface)
                            .shadow(color: .black.opacity(0.08), radius: 2, y: 1)
                    }
                }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Spreadsheet

    private var tableEditorArea: some View {
        let rows = document.grid.normalizedRows
        let colCount = document.grid.columnCount

        return GeometryReader { geo in
            ScrollViewReader { proxy in
                ScrollView([.horizontal, .vertical], showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 0) {
                            Color.fillSubtle.frame(width: rowHeaderWidth, height: 28)
                            ForEach(0..<colCount, id: \.self) { col in
                                let isOn = selectedCol == col
                                Text(TableGrid.columnLetter(col))
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundStyle(isOn ? Color.brand : Color.inkTertiary)
                                    .frame(width: cellWidth, height: 28)
                                    .background(isOn ? Color.brandSoft : Color.fillSubtle)
                                    .overlay(alignment: .trailing) { Color.hairline.opacity(0.5).frame(width: 0.5) }
                                    .onTapGesture { select(row: selectedRow ?? 0, col: col) }
                            }
                        }
                        .overlay(alignment: .bottom) { Color.hairline.frame(height: 0.5) }

                        ForEach(0..<rows.count, id: \.self) { row in
                            let isHeader = document.grid.hasHeaderRow && row == 0
                            HStack(spacing: 0) {
                                Text("\(row + 1)")
                                    .font(.system(size: 11, weight: .bold).monospacedDigit())
                                    .foregroundStyle(selectedRow == row ? Color.brand : Color.inkTertiary)
                                    .frame(width: rowHeaderWidth, height: cellHeight)
                                    .background(selectedRow == row ? Color.brandSoft : Color.fillSubtle)
                                    .overlay(alignment: .trailing) { Color.hairline.frame(width: 0.5) }

                                ForEach(0..<colCount, id: \.self) { col in
                                    cellView(value: rows[row][col], row: row, col: col, isHeader: isHeader)
                                        .id("cell-\(row)-\(col)")
                                }
                            }
                        }
                    }
                    .frame(minWidth: geo.size.width, minHeight: geo.size.height, alignment: .topLeading)
                    .background(Color.surface)
                }
                .background(Color.surface)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Color.hairline, lineWidth: 0.5))
                .accessibilityIdentifier("spreadsheetGrid")
                .onChange(of: selectedRow) { _, _ in scrollToSelection(proxy) }
                .onChange(of: selectedCol) { _, _ in scrollToSelection(proxy) }
            }
        }
        .padding(.horizontal, 12)
    }

    private func cellView(value: String, row: Int, col: Int, isHeader: Bool) -> some View {
        let isSelected = selectedRow == row && selectedCol == col
        let inBand = !isSelected && (selectedRow == row || selectedCol == col)
        let isNumeric = !isHeader && TableGrid.parseNumber(value) != nil
        let zebra = !isHeader && row % 2 == 0

        let background: Color = {
            if isSelected { return Color.surface }
            if isHeader { return Color.brandSoft }
            if inBand { return Color.brand.opacity(0.05) }
            return zebra ? Color.fillSubtle : Color.surface
        }()

        return Text(value.isEmpty ? "—" : value)
            .font(isHeader ? .subheadline.weight(.bold) : .subheadline)
            .monospacedDigit()
            .foregroundStyle(value.isEmpty ? Color.inkTertiary : (isHeader ? Color.brand : Color.ink))
            .lineLimit(1)
            .padding(.horizontal, 10)
            .frame(width: cellWidth, height: cellHeight, alignment: isNumeric ? .trailing : .leading)
            .background(background)
            .overlay(alignment: .trailing) { Color.hairline.opacity(0.4).frame(width: 0.5) }
            .overlay(alignment: .bottom) { Color.hairline.opacity(0.4).frame(height: 0.5) }
            .overlay {
                if isSelected {
                    RoundedRectangle(cornerRadius: 3).stroke(Color.brand, lineWidth: 2).padding(1)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                select(row: row, col: col)
                cellFieldFocused = true
            }
    }

    private func cellEditorCard(row: Int, col: Int) -> some View {
        HStack(spacing: 8) {
            Text("\(TableGrid.columnLetter(col))\(row + 1)")
                .font(.system(size: 12, weight: .heavy, design: .monospaced))
                .foregroundStyle(Color.brand)
                .frame(minWidth: 40)
                .padding(.vertical, 7)
                .background(Color.brandSoft, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            TextField(String(localized: "editor.cellPlaceholder", defaultValue: "Empty cell"), text: cellBinding(row: row, col: col))
                .font(.body)
                .focused($cellFieldFocused)
                .submitLabel(.next)
                .onSubmit { moveSelection(by: 1); cellFieldFocused = true }
                .padding(.horizontal, 10)
                .frame(height: 38)
                .background(Color.fillSubtle, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(cellFieldFocused ? Color.brand : Color.hairline, lineWidth: cellFieldFocused ? 1.5 : 0.5)
                )

            stepButton("chevron.left") { moveSelection(by: -1) }
            stepButton("chevron.right") { moveSelection(by: 1) }
        }
        .cardStyle(padding: 10, radius: 16)
        .padding(.horizontal, 12)
        .padding(.top, 10)
    }

    private func stepButton(_ icon: String, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.select()
            action()
        } label: {
            Image(systemName: icon)
                .font(.footnote.weight(.bold))
                .foregroundStyle(Color.ink)
                .frame(width: 34, height: 38)
                .background(Color.fillMuted, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(PressableButtonStyle())
    }

    private var tableToolbar: some View {
        HStack(spacing: 0) {
            toolButton("rectangle.stack.badge.plus", String(localized: "editor.addRow", defaultValue: "Row")) {
                document.grid.addRow()
                select(row: document.grid.rowCount - 1, col: selectedCol ?? 0)
                persist()
            }
            toolButton("rectangle.split.3x1", String(localized: "editor.addCol", defaultValue: "Column")) {
                document.grid.addColumn()
                select(row: selectedRow ?? 0, col: document.grid.columnCount - 1)
                persist()
            }
            toolButton(document.grid.hasHeaderRow ? "checkmark.rectangle.fill" : "rectangle",
                       String(localized: "editor.header", defaultValue: "Header")) {
                document.grid.hasHeaderRow.toggle()
                persist()
            }
            toolButton("trash", String(localized: "editor.delete", defaultValue: "Delete"), role: .destructive,
                       disabled: selectedRow == nil || document.grid.rowCount <= 1) {
                guard let row = selectedRow else { return }
                document.grid.deleteRow(at: row)
                selectedRow = max(0, min(row, document.grid.rowCount - 1))
                persist()
                showToast(String(localized: "editor.rowDeleted", defaultValue: "Row deleted"), icon: "trash")
            }
            toolButton("doc.on.doc", String(localized: "editor.copy", defaultValue: "Copy")) {
                UIPasteboard.general.string = ExportService.tsvString(from: document.grid)
                showToast(String(localized: "editor.copiedSheets", defaultValue: "Copied — paste into Excel or Sheets"), icon: "doc.on.doc.fill")
            }
        }
        .padding(.top, 10)
        .padding(.bottom, 6)
        .background(Color.surface.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Color.hairline.frame(height: 0.5) }
        .padding(.top, 10)
    }

    private func toolButton(_ icon: String, _ title: String, role: ButtonRole? = nil, disabled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(role: role) {
            Haptics.tap()
            action()
        } label: {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 18, weight: .medium))
                    .foregroundStyle(role == .destructive ? Color.red : Color.brand)
                Text(title).font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(role == .destructive ? Color.red : Color.ink)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(disabled)
        .opacity(disabled ? 0.35 : 1)
    }

    // MARK: - Text Mode

    private var wordCount: Int {
        document.extractedText.split(whereSeparator: \.isWhitespace).count
    }

    private var textEditorArea: some View {
        TextEditor(text: $document.extractedText)
            .font(.system(size: 16))
            .lineSpacing(5)
            .foregroundStyle(Color.ink)
            .scrollContentBackground(.hidden)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.surface)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.hairline, lineWidth: 0.5))
            .padding(.horizontal, 12)
            .onChange(of: document.extractedText) { _, _ in store.update(document) }
    }

    private var textToolbar: some View {
        HStack(spacing: 0) {
            toolButton("wand.and.stars", String(localized: "editor.cleanBreaks", defaultValue: "Clean")) {
                document.extractedText = document.extractedText
                    .replacingOccurrences(of: "\r\n", with: "\n")
                    .components(separatedBy: "\n\n")
                    .map {
                        $0.replacingOccurrences(of: "\n", with: " ")
                          .replacingOccurrences(of: "[ \\t]{2,}", with: " ", options: .regularExpression)
                          .trimmingCharacters(in: .whitespaces)
                    }
                    .joined(separator: "\n\n")
                persist()
                showToast(String(localized: "editor.cleaned", defaultValue: "Line breaks cleaned"), icon: "wand.and.stars")
            }
            toolButton("eye", String(localized: "editor.original", defaultValue: "Original"), disabled: document.imageFileName == nil) {
                showSourceImage = true
            }
            toolButton("doc.on.doc", String(localized: "editor.copy", defaultValue: "Copy")) {
                UIPasteboard.general.string = document.extractedText
                showToast(String(localized: "editor.copied", defaultValue: "Copied to Clipboard"), icon: "doc.on.doc.fill")
            }
            toolButton("square.and.arrow.up", String(localized: "editor.share", defaultValue: "Share")) {
                store.update(document)
                showExportSheet = true
            }
        }
        .padding(.top, 10)
        .padding(.bottom, 6)
        .background(Color.surface.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Color.hairline.frame(height: 0.5) }
        .padding(.top, 10)
    }

    // MARK: - Source Image

    private var sourceImageSheet: some View {
        NavigationStack {
            Group {
                if let img = store.loadImage(for: document) {
                    ScrollView([.horizontal, .vertical]) {
                        Image(uiImage: img).resizable().scaledToFit().padding()
                    }
                } else {
                    ContentUnavailableView("Original not available", systemImage: "photo")
                }
            }
            .background(Color.canvas)
            .navigationTitle(String(localized: "editor.originalScan", defaultValue: "Original Scan"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(String(localized: "common.done", defaultValue: "Done")) { showSourceImage = false }
                }
            }
        }
    }

    // MARK: - Helpers

    private func cellBinding(row: Int, col: Int) -> Binding<String> {
        Binding(
            get: {
                let rows = document.grid.normalizedRows
                guard row < rows.count, col < rows[row].count else { return "" }
                return rows[row][col]
            },
            set: { document.grid.updateCell(row: row, col: col, value: $0) }
        )
    }

    private func select(row: Int, col: Int) {
        selectedRow = row
        selectedCol = col
        Haptics.select()
    }

    private func moveSelection(by delta: Int) {
        let cols = document.grid.columnCount
        let total = document.grid.rowCount * cols
        let current = (selectedRow ?? 0) * cols + (selectedCol ?? 0)
        let next = min(max(current + delta, 0), total - 1)
        selectedRow = next / cols
        selectedCol = next % cols
        persist()
    }

    private func scrollToSelection(_ proxy: ScrollViewProxy) {
        guard let r = selectedRow, let c = selectedCol else { return }
        withAnimation(.easeInOut(duration: 0.2)) {
            proxy.scrollTo("cell-\(r)-\(c)", anchor: nil)
        }
    }

    private func persist() { store.update(document) }

    private func showToast(_ message: String, icon: String) {
        toastIcon = icon
        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { toastMessage = message }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.7) {
            withAnimation(.easeOut(duration: 0.2)) { toastMessage = nil }
        }
    }

    private func formatSum(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 2
        return formatter.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
    }
}

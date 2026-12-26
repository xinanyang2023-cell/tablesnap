import SwiftUI

struct ExportSheetView: View {
    @Environment(\.dismiss) private var dismiss
    let document: ScanDocument

    @State private var shareURL: URL?
    @State private var showShareSheet = false
    @State private var copied = false
    @State private var errorMessage: String?

    private var isTable: Bool { document.mode == .table }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(String(localized: "export.title", defaultValue: "Export"))
                        .font(.title3.weight(.heavy))
                        .foregroundStyle(Color.ink)
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color.inkSecondary)
                            .frame(width: 30, height: 30)
                            .background(Color.fillMuted, in: Circle())
                    }
                    .accessibilityIdentifier("exportDoneButton")
                }
                .padding(.top, 18)

                summaryCard.padding(.top, 14)

                VStack(spacing: 10) {
                    Button {
                        if isTable { export(.xlsx) } else { copyContent() }
                    } label: {
                        HStack(spacing: 9) {
                            Image(systemName: isTable ? "tablecells.fill" : "doc.on.doc.fill")
                            Text(isTable
                                 ? String(localized: "export.primaryExcel", defaultValue: "Export to Excel (.xlsx)")
                                 : String(localized: "export.primaryCopy", defaultValue: "Copy All Text"))
                        }
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 56)
                        .background(Theme.heroGradient, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .shadow(color: Color.brand.opacity(0.3), radius: 12, y: 6)
                    }
                    .buttonStyle(PressableButtonStyle())
                    .accessibilityIdentifier("export_primary")

                    Button {
                        if isTable { copyContent() } else { export(.txt) }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: isTable ? (copied ? "checkmark.circle.fill" : "doc.on.clipboard") : "square.and.arrow.up")
                                .foregroundStyle(isTable && copied ? Color.brand : Color.ink)
                            Text(isTable
                                 ? (copied
                                    ? String(localized: "export.copiedDone", defaultValue: "Copied! Paste into Excel or Sheets")
                                    : String(localized: "export.quickCopy", defaultValue: "Copy for Google Sheets"))
                                 : String(localized: "export.shareTxt", defaultValue: "Save / Share Text File (.txt)"))
                        }
                        .font(.body.weight(.bold))
                        .foregroundStyle(Color.ink)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(Color.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.hairline, lineWidth: 1))
                    }
                    .buttonStyle(PressableButtonStyle())
                    .accessibilityIdentifier("quickCopyButton")
                }
                .padding(.top, 14)

                Text(String(localized: "export.more", defaultValue: "More formats").uppercased())
                    .font(.caption.weight(.bold))
                    .tracking(0.4)
                    .foregroundStyle(Color.inkSecondary)
                    .padding(.top, 22)
                    .padding(.bottom, 8)
                    .padding(.leading, 4)

                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)],
                    spacing: 10
                ) {
                    ForEach(secondaryFormats) { format in
                        formatTile(format)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 30)
        }
        .background(Color.canvas.ignoresSafeArea())
        .sheet(isPresented: $showShareSheet) {
            if let shareURL { ShareSheet(items: [shareURL]) }
        }
        .alert("Export Error", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private var summaryCard: some View {
        HStack(spacing: 12) {
            DocThumbnail(mode: document.mode)
            VStack(alignment: .leading, spacing: 3) {
                Text(document.title)
                    .font(.body.weight(.heavy))
                    .foregroundStyle(Color.ink)
                    .lineLimit(1)
                Text(isTable
                     ? "\(document.grid.rowCount) rows · \(document.grid.columnCount) columns"
                     : document.previewSubtitle)
                    .font(.caption)
                    .foregroundStyle(Color.inkSecondary)
            }
            Spacer()
        }
        .cardStyle(padding: 12, radius: 18)
    }

    private var secondaryFormats: [ExportFormat] {
        isTable ? [.csv, .pdf, .markdown, .txt] : [.pdf, .markdown]
    }

    private func tileColors(_ format: ExportFormat) -> (Color, String) {
        switch format {
        case .xlsx: return (.brand, "tablecells.fill")
        case .csv: return (Color(UIColor(hex: 0x10B981)), "doc.plaintext")
        case .pdf: return (Color(UIColor(hex: 0xEF4444)), "doc.richtext")
        case .markdown: return (Color(UIColor(hex: 0x8B5CF6)), "number")
        case .txt: return (.textModeBlue, "text.alignleft")
        }
    }

    private func tileTitle(_ format: ExportFormat) -> String {
        switch format {
        case .xlsx: return "Excel"
        case .csv: return "CSV"
        case .pdf: return "PDF"
        case .markdown: return "Markdown"
        case .txt: return String(localized: "export.plainText", defaultValue: "Plain Text")
        }
    }

    private func formatTile(_ format: ExportFormat) -> some View {
        let (tint, icon) = tileColors(format)
        return Button { export(format) } label: {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 36, height: 36)
                    .background(tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(tileTitle(format))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Color.ink)
                    Text(format.subtitle)
                        .font(.caption2)
                        .foregroundStyle(Color.inkSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardStyle(padding: 14, radius: 18)
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityIdentifier("export_\(format.rawValue)")
    }

    private func copyContent() {
        UIPasteboard.general.string = isTable ? ExportService.tsvString(from: document.grid) : document.extractedText
        Haptics.success()
        withAnimation(.spring(response: 0.3)) { copied = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
            withAnimation { copied = false }
        }
    }

    private func export(_ format: ExportFormat) {
        do {
            shareURL = try ExportService.exportFile(document: document, format: format)
            Haptics.tap()
            showShareSheet = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

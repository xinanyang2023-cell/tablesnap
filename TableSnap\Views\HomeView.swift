import SwiftUI
import PhotosUI
import VisionKit
import UniformTypeIdentifiers

struct HomeView: View {
    @EnvironmentObject private var store: DocumentStore
    @EnvironmentObject private var subscription: SubscriptionManager

    @AppStorage("tablesnap.lastMode") private var selectedModeRaw: String = ScanMode.table.rawValue
    @State private var filterMode: ScanMode? = nil
    @State private var searchText: String = ""

    @State private var showScanner = false
    @State private var showPDFImporter = false
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var showPaywall = false
    @State private var showSettings = false

    @State private var isProcessing = false
    @State private var processingStep = 0
    @State private var activeDocument: ScanDocument?
    @State private var alertMessage: String?

    @Namespace private var modeNamespace

    private let extractionService = HybridExtractionService()

    private var selectedMode: ScanMode {
        ScanMode(rawValue: selectedModeRaw) ?? .table
    }

    private var canScan: Bool {
        store.canPerformScan(isPro: subscription.isPro)
    }

    private var filteredDocuments: [ScanDocument] {
        store.documents
            .filter { doc in
                if let filterMode, doc.mode != filterMode { return false }
                if !searchText.isEmpty {
                    let q = searchText.lowercased()
                    return doc.title.lowercased().contains(q) || doc.extractedText.lowercased().contains(q)
                }
                return true
            }
            .sorted { lhs, rhs in
                if lhs.isPinned != rhs.isPinned { return lhs.isPinned }
                return lhs.updatedAt > rhs.updatedAt
            }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color.canvas.ignoresSafeArea()

                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        header
                        heroCard
                            .padding(.top, 16)
                        recentSection
                            .padding(.top, 26)
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 36)
                }
                .scrollDismissesKeyboard(.immediately)

                if isProcessing {
                    ProcessingView(step: processingStep, mode: selectedMode)
                        .transition(.opacity)
                        .zIndex(10)
                }
            }
            .animation(.easeInOut(duration: 0.25), value: isProcessing)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $activeDocument) { doc in
                DocumentEditorView(document: doc)
            }
            .fullScreenCover(isPresented: $showScanner) {
                DocumentCameraView(
                    onScanCompleted: { images in
                        showScanner = false
                        if let first = images.first { processImage(first) }
                    },
                    onCancel: { showScanner = false },
                    onError: { err in
                        showScanner = false
                        alertMessage = err.localizedDescription
                    }
                )
                .ignoresSafeArea()
            }
            .fileImporter(isPresented: $showPDFImporter, allowedContentTypes: [.pdf], allowsMultipleSelection: false) { result in
                switch result {
                case .success(let urls):
                    if let url = urls.first, let img = VisionExtractionEngine.renderFirstPage(ofPDF: url) {
                        processImage(img)
                    } else {
                        alertMessage = String(localized: "error.pdfFailed", defaultValue: "Could not read the selected PDF page.")
                    }
                case .failure(let error):
                    alertMessage = error.localizedDescription
                }
            }
            .onChange(of: selectedPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                        processImage(image)
                    }
                    selectedPhotoItem = nil
                }
            }
            .sheet(isPresented: $showPaywall) { PaywallView() }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .alert(String(localized: "common.notice", defaultValue: "Notice"), isPresented: Binding(
                get: { alertMessage != nil },
                set: { if !$0 { alertMessage = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(alertMessage ?? "")
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(greeting)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Color.inkSecondary)
                    Text("TableSnap")
                        .font(.system(size: 32, weight: .heavy))
                        .tracking(-0.8)
                        .foregroundStyle(Color.ink)
                }
                Spacer()
                HStack(spacing: 8) {
                    Button {
                        if !subscription.isPro { showPaywall = true }
                    } label: {
                        ProBadge(active: subscription.isPro)
                    }
                    .buttonStyle(PressableButtonStyle())
                    .accessibilityIdentifier("proUpgradeButton")

                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Color.ink)
                            .frame(width: 36, height: 36)
                            .background(Color.surface, in: Circle())
                            .shadow(color: .black.opacity(0.06), radius: 6, y: 2)
                    }
                    .buttonStyle(PressableButtonStyle())
                    .accessibilityIdentifier("settingsButton")
                }
                .padding(.bottom, 4)
            }

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.subheadline)
                    .foregroundStyle(Color.inkTertiary)
                TextField(String(localized: "home.search", defaultValue: "Search scans"), text: $searchText)
                    .font(.body)
                    .submitLabel(.search)
                if !searchText.isEmpty {
                    Button { searchText = "" } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Color.inkTertiary)
                    }
                }
            }
            .padding(.horizontal, 12)
            .frame(height: 40)
            .background(Color.fillMuted, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .padding(.top, 8)
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<12: return String(localized: "home.morning", defaultValue: "Good morning")
        case 12..<18: return String(localized: "home.afternoon", defaultValue: "Good afternoon")
        default: return String(localized: "home.evening", defaultValue: "Good evening")
        }
    }

    // MARK: - Hero

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            modeSwitcher

            Text(selectedMode == .table
                 ? String(localized: "home.heroTable", defaultValue: "Paper table to Excel")
                 : String(localized: "home.heroText", defaultValue: "Any page to clean text"))
                .font(.system(size: 23, weight: .heavy))
                .tracking(-0.4)
                .padding(.top, 18)
                .contentTransition(.opacity)

            Text(selectedMode == .table
                 ? String(localized: "home.heroTableSub", defaultValue: "Auto-detects rows, columns & headers. Edit, then export .xlsx or .csv.")
                 : String(localized: "home.heroTextSub", defaultValue: "Extracts crisp, paragraph-ready text from letters, contracts & notes."))
                .font(.subheadline)
                .opacity(0.86)
                .padding(.top, 4)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                Button {
                    triggerCameraScan()
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "camera.fill")
                        Text(String(localized: "home.scanCamera", defaultValue: "Scan with Camera"))
                            .lineLimit(1)
                            .minimumScaleFactor(0.82)
                    }
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(Color.brandDeep)
                    .padding(.horizontal, 12)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
                }
                .buttonStyle(PressableButtonStyle())
                .accessibilityIdentifier("primaryScanButton")

                photoImportButton
                pdfImportButton
            }
            .padding(.top, 16)

            if !subscription.isPro {
                freeUsageBar.padding(.top, 16)
            }
        }
        .foregroundStyle(.white)
        .padding(16)
        .background {
            ZStack {
                Theme.heroGradient
                GridPattern()
                    .stroke(.white.opacity(0.12), lineWidth: 1)
                    .mask(LinearGradient(colors: [.white, .clear], startPoint: .topLeading, endPoint: .bottomTrailing))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: Color.brand.opacity(0.3), radius: 18, y: 10)
    }

    private var modeSwitcher: some View {
        HStack(spacing: 0) {
            ForEach(ScanMode.allCases) { mode in
                let isOn = selectedMode == mode
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                        selectedModeRaw = mode.rawValue
                    }
                    Haptics.select()
                } label: {
                    Label(mode.localizedTitle, systemImage: mode.systemImage)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(isOn ? Color.brandDeep : .white.opacity(0.92))
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background {
                            if isOn {
                                Capsule()
                                    .fill(.white)
                                    .shadow(color: .black.opacity(0.12), radius: 4, y: 2)
                                    .matchedGeometryEffect(id: "modeThumb", in: modeNamespace)
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(.white.opacity(0.16), in: Capsule())
        .accessibilityIdentifier("scanModePicker")
    }

    private func squareIcon(_ systemName: String, label: String) -> some View {
        VStack(spacing: 2) {
            Image(systemName: systemName).font(.system(size: 16, weight: .semibold))
            Text(label).font(.system(size: 9.5, weight: .bold))
        }
        .foregroundStyle(.white)
        .frame(width: 50, height: 54)
        .background(.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    @ViewBuilder
    private var photoImportButton: some View {
        let label = String(localized: "home.photos", defaultValue: "Photos")
        if canScan {
            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                squareIcon("photo.on.rectangle", label: label)
            }
            .buttonStyle(PressableButtonStyle())
        } else {
            Button { showPaywall = true } label: { squareIcon("photo.on.rectangle", label: label) }
                .buttonStyle(PressableButtonStyle())
        }
    }

    private var pdfImportButton: some View {
        Button {
            if canScan { showPDFImporter = true } else { showPaywall = true }
        } label: {
            squareIcon("doc.fill", label: "PDF")
        }
        .buttonStyle(PressableButtonStyle())
    }

    private var freeUsageBar: some View {
        let remaining = store.remainingFreeScans
        let total = DocumentStore.maxFreeScans
        return VStack(alignment: .leading, spacing: 8) {
            Rectangle().fill(.white.opacity(0.18)).frame(height: 1).padding(.bottom, 6)
            HStack {
                Text(String(localized: "home.freeLeft", defaultValue: "\(remaining) / \(total) free scans left"))
                    .font(.caption.weight(.bold))
                    .monospacedDigit()
                Spacer()
                Button { showPaywall = true } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "sparkles")
                        Text(String(localized: "home.goUnlimited", defaultValue: "Go Unlimited"))
                    }
                    .font(.caption.weight(.heavy))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.white.opacity(0.2), in: Capsule())
                }
                .buttonStyle(PressableButtonStyle())
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.22))
                    Capsule().fill(.white)
                        .frame(width: geo.size.width * CGFloat(remaining) / CGFloat(max(total, 1)))
                }
            }
            .frame(height: 6)
        }
    }

    // MARK: - Recent

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(String(localized: "home.recent", defaultValue: "Recent"))
                    .font(.title3.weight(.heavy))
                    .foregroundStyle(Color.ink)
                Spacer()
                filterSegment
            }

            if filteredDocuments.isEmpty {
                if store.documents.isEmpty {
                    emptyStateCard
                } else {
                    Text(String(localized: "home.noResults", defaultValue: "No matching scans"))
                        .font(.subheadline)
                        .foregroundStyle(Color.inkSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 30)
                }
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(filteredDocuments) { doc in
                        Button {
                            Haptics.tap()
                            activeDocument = doc
                        } label: {
                            DocumentRowCard(document: doc)
                        }
                        .buttonStyle(PressableButtonStyle())
                        .accessibilityIdentifier("docRow_\(doc.title)")
                        .contextMenu {
                            Button { store.togglePin(doc) } label: {
                                Label(doc.isPinned ? "Unpin" : "Pin", systemImage: doc.isPinned ? "pin.slash" : "pin")
                            }
                            Button(role: .destructive) { store.delete(doc) } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
    }

    private var filterSegment: some View {
        HStack(spacing: 0) {
            filterChip(String(localized: "filter.all", defaultValue: "All"), mode: nil)
            filterChip(String(localized: "filter.tables", defaultValue: "Tables"), mode: .table)
            filterChip(String(localized: "filter.text", defaultValue: "Text"), mode: .text)
        }
        .padding(3)
        .background(Color.fillMuted, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func filterChip(_ title: String, mode: ScanMode?) -> some View {
        let isOn = filterMode == mode
        return Button {
            withAnimation(.easeInOut(duration: 0.15)) { filterMode = mode }
            Haptics.select()
        } label: {
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(isOn ? Color.ink : Color.inkSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background {
                    if isOn {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.surface)
                            .shadow(color: .black.opacity(0.08), radius: 2, y: 1)
                    }
                }
        }
        .buttonStyle(.plain)
    }

    private var emptyStateCard: some View {
        VStack(spacing: 0) {
            Image(systemName: "tablecells")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(Color.brand)
                .frame(width: 64, height: 64)
                .background(Color.brandSoft, in: RoundedRectangle(cornerRadius: 20, style: .continuous))

            Text(String(localized: "home.emptyTitle", defaultValue: "Your scans will live here"))
                .font(.headline.weight(.heavy))
                .foregroundStyle(Color.ink)
                .padding(.top, 12)
            Text(String(localized: "home.emptyDesc", defaultValue: "Three steps, about ten seconds."))
                .font(.subheadline)
                .foregroundStyle(Color.inkSecondary)
                .padding(.top, 4)

            HStack {
                emptyStep("camera.fill", String(localized: "home.stepSnap", defaultValue: "Snap"))
                emptyStep("wand.and.stars", String(localized: "home.stepReview", defaultValue: "Review"))
                emptyStep("square.and.arrow.up", String(localized: "home.stepExport", defaultValue: "Export"))
            }
            .padding(.top, 18)

            Button {
                let saved = store.add(DocumentStore.demoDocuments()[0])
                activeDocument = saved
            } label: {
                Label(String(localized: "home.trySample", defaultValue: "Try a sample table"), systemImage: "sparkles")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.ink)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(Color.fillSubtle, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.hairline, lineWidth: 1))
            }
            .buttonStyle(PressableButtonStyle())
            .padding(.top, 18)
        }
        .frame(maxWidth: .infinity)
        .cardStyle(padding: 22)
    }

    private func emptyStep(_ icon: String, _ title: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.brand)
                .frame(width: 42, height: 42)
                .background(Color.brandSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            Text(title)
                .font(.caption.weight(.bold))
                .foregroundStyle(Color.inkSecondary)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Actions

    private func triggerCameraScan() {
        guard canScan else {
            Haptics.warning()
            showPaywall = true
            return
        }
        Haptics.tap()
        if VNDocumentCameraViewController.isSupported {
            showScanner = true
        } else {
            alertMessage = String(localized: "error.noCamera", defaultValue: "Document camera is unavailable on this device. Use Photos or PDF instead.")
        }
    }

    private func processImage(_ image: UIImage) {
        guard canScan else {
            showPaywall = true
            return
        }
        let mode = selectedMode
        processingStep = 0
        isProcessing = true

        Task {
            let stepper = Task { @MainActor in
                for step in 1...2 {
                    try? await Task.sleep(nanoseconds: 450_000_000)
                    processingStep = step
                }
            }
            do {
                let result = try await extractionService.extract(from: image, mode: mode)
                stepper.cancel()
                processingStep = 3
                try? await Task.sleep(nanoseconds: 250_000_000)
                let newDoc = ScanDocument(
                    title: result.title,
                    mode: result.mode,
                    engine: result.engine,
                    grid: result.grid,
                    extractedText: result.text
                )
                let saved = store.add(newDoc, image: image)
                store.recordScanUsage(isPro: subscription.isPro)
                isProcessing = false
                Haptics.success()
                try? await Task.sleep(nanoseconds: 350_000_000)
                activeDocument = saved
            } catch {
                stepper.cancel()
                isProcessing = false
                Haptics.warning()
                alertMessage = error.localizedDescription
            }
        }
    }
}

// MARK: - Row Card

private struct DocumentRowCard: View {
    let document: ScanDocument

    var body: some View {
        HStack(spacing: 13) {
            DocThumbnail(mode: document.mode)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    if document.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.caption2)
                            .foregroundStyle(Color.proAmber)
                    }
                    Text(document.title)
                        .font(.body.weight(.bold))
                        .foregroundStyle(Color.ink)
                        .lineLimit(1)
                }

                HStack(spacing: 6) {
                    Text(document.mode == .table ? "XLSX" : "TEXT")
                        .font(.system(size: 10, weight: .heavy))
                        .tracking(0.4)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .foregroundStyle(document.mode == .table ? Color.brand : Color.textModeBlue)
                        .background(document.mode == .table ? Color.brandSoft : Color.textModeSoft,
                                    in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    Text(document.previewSubtitle)
                        .monospacedDigit()
                    Circle().fill(Color.inkTertiary).frame(width: 3, height: 3)
                    Text(document.updatedAt, style: .relative)
                        .lineLimit(1)
                }
                .font(.caption)
                .foregroundStyle(Color.inkSecondary)
            }

            Spacer(minLength: 4)

            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.inkTertiary)
        }
        .cardStyle(padding: 12, radius: 18)
    }
}

// MARK: - Processing

private struct ProcessingView: View {
    let step: Int
    let mode: ScanMode
    @State private var scanOffset: CGFloat = -60

    private var steps: [String] {
        [
            String(localized: "proc.edges", defaultValue: "Detecting page edges"),
            String(localized: "proc.reading", defaultValue: "Reading text"),
            mode == .table
                ? String(localized: "proc.table", defaultValue: "Rebuilding rows & columns")
                : String(localized: "proc.paragraphs", defaultValue: "Formatting paragraphs")
        ]
    }

    var body: some View {
        ZStack {
            Color(red: 0.02, green: 0.03, blue: 0.04).ignoresSafeArea()
            VStack(spacing: 34) {
                ZStack(alignment: .top) {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color(white: 0.97))
                        .frame(width: 220, height: 280)
                        .overlay(alignment: .top) {
                            VStack(spacing: 13) {
                                ForEach(0..<11, id: \.self) { row in
                                    HStack(spacing: 8) {
                                        ForEach(0..<3, id: \.self) { _ in
                                            RoundedRectangle(cornerRadius: 2)
                                                .fill(Color(white: row == 0 ? 0.45 : 0.82))
                                                .frame(height: 8)
                                        }
                                    }
                                }
                            }
                            .padding(22)
                        }
                    LinearGradient(colors: [.clear, Color(red: 0.18, green: 0.83, blue: 0.75).opacity(0.45)],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(width: 220, height: 60)
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(Color(red: 0.18, green: 0.83, blue: 0.75)).frame(height: 2)
                        }
                        .offset(y: scanOffset)
                }
                .frame(width: 220, height: 280)
                .clipped()
                .rotation3DEffect(.degrees(8), axis: (x: 1, y: 0, z: 0))
                .shadow(color: .black.opacity(0.5), radius: 24, y: 16)

                VStack(alignment: .leading, spacing: 12) {
                    ForEach(steps.indices, id: \.self) { i in
                        HStack(spacing: 10) {
                            Image(systemName: step > i ? "checkmark.circle.fill" : "circle.dotted")
                                .foregroundStyle(step > i ? Color(red: 0.18, green: 0.83, blue: 0.75) : .white.opacity(0.6))
                            Text(steps[i])
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .opacity(step >= i ? 1 : 0.35)
                        .animation(.easeInOut(duration: 0.25), value: step)
                    }
                }
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) {
                scanOffset = 230
            }
        }
    }
}

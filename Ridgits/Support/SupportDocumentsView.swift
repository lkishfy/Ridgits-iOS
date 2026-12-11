import PDFKit
import SwiftUI

/// A document in a consultant's inbox.
struct SupportDocumentItem: Identifiable, Hashable {
    let id: String
    let title: String
    let summary: String
    let version: String
    let requiresSignature: Bool
    /// The statement the consultant agrees to when signing.
    let acknowledgement: String
    let fileURL: URL?
    let signedName: String?
    let signedAt: Date?
    /// The drawn signature image, once signed.
    var signatureURL: URL? = nil

    var needsSignature: Bool { requiresSignature && signedAt == nil }
}

/// The consultant's document inbox: everything Ridgits has shared with them, unsigned items first.
struct SupportDocumentsView: View {
    @EnvironmentObject private var store: SupportStore
    @Environment(\.dismiss) private var dismiss

    @State private var openDocument: SupportDocumentItem?

    private var sorted: [SupportDocumentItem] {
        store.documents.sorted { ($0.needsSignature ? 0 : 1) < ($1.needsSignature ? 0 : 1) }
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    if store.documents.isEmpty {
                        Text("No documents yet. Anything Ridgits shares with you will show up here.")
                            .font(RidgitsTypography.body(14))
                            .foregroundStyle(RidgitsColors.textSecondary)
                            .padding(.top, 24)
                    }
                    ForEach(sorted) { document in
                        Button {
                            openDocument = document
                        } label: {
                            row(document)
                        }
                        .buttonStyle(RidgitsHapticPlainButtonStyle())
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 32)
            }
            .background(RidgitsColors.feedBackground)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Documents")
                        .font(RidgitsTypography.navLabel(15))
                        .foregroundStyle(RidgitsColors.textHeadline)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                        .font(RidgitsTypography.label(14))
                        .foregroundStyle(RidgitsColors.textHeadline)
                }
            }
            .task { await store.loadDocuments() }
            .sheet(item: $openDocument) { document in
                SupportDocumentReaderView(document: document)
                    .environmentObject(store)
            }
        }
    }

    private func row(_ document: SupportDocumentItem) -> some View {
        RidgitsCard {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: document.needsSignature ? "signature" : "doc.text")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(document.needsSignature ? RidgitsColors.pokeOrange : RidgitsColors.textSecondary)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 4) {
                    Text(document.title)
                        .font(RidgitsTypography.label(15))
                        .foregroundStyle(RidgitsColors.textHeadline)
                        .multilineTextAlignment(.leading)
                    if !document.summary.isEmpty {
                        Text(document.summary)
                            .font(RidgitsTypography.body(13))
                            .foregroundStyle(RidgitsColors.textSecondary)
                            .multilineTextAlignment(.leading)
                    }
                    Text(statusLine(document))
                        .font(RidgitsTypography.caption(12))
                        .foregroundStyle(document.needsSignature ? RidgitsColors.pokeOrange : RidgitsColors.textMuted)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(RidgitsColors.textMuted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func statusLine(_ document: SupportDocumentItem) -> String {
        if document.needsSignature { return "Read and sign before you take calls" }
        if let signedAt = document.signedAt {
            return "Signed \(signedAt.formatted(date: .abbreviated, time: .omitted)) · v\(document.version)"
        }
        return "For reading · v\(document.version)"
    }
}

/// Shows one document. When it needs a signature, the sign box unlocks after the last page is reached.
struct SupportDocumentReaderView: View {
    let document: SupportDocumentItem

    @EnvironmentObject private var store: SupportStore
    @Environment(\.dismiss) private var dismiss

    @State private var pdf: PDFDocument?
    @State private var loadFailed = false
    @State private var reachedEnd = false
    @State private var showSignSheet = false

    /// Latest copy from the store, so the view updates once the document is signed.
    private var current: SupportDocumentItem {
        store.documents.first { $0.id == document.id } ?? document
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                content
                if current.requiresSignature { signBar }
            }
            .background(RidgitsColors.feedBackground)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(document.title)
                        .font(RidgitsTypography.navLabel(15))
                        .foregroundStyle(RidgitsColors.textHeadline)
                        .lineLimit(1)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                        .font(RidgitsTypography.label(14))
                        .foregroundStyle(RidgitsColors.textHeadline)
                }
            }
        }
        .task { await load() }
        .sheet(isPresented: $showSignSheet) {
            SupportSignSheet(document: current)
                .environmentObject(store)
        }
    }

    @ViewBuilder
    private var content: some View {
        if let pdf {
            SupportPDFView(document: pdf) { reachedEnd = true }
        } else if loadFailed {
            VStack(spacing: 12) {
                Text("This document couldn't be loaded.")
                    .font(RidgitsTypography.body(14))
                    .foregroundStyle(RidgitsColors.textSecondary)
                RidgitsSecondaryButton(title: "Try again") {
                    Task { await load() }
                }
                .frame(maxWidth: 200)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ProgressView()
                .tint(RidgitsColors.textSecondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var signBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let signedAt = current.signedAt, let name = current.signedName {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.seal.fill")
                                .foregroundStyle(RidgitsColors.forestGreen)
                            Text("Signed")
                                .font(RidgitsTypography.label(13))
                                .foregroundStyle(RidgitsColors.textHeadline)
                        }
                        Text("Name: \(name)")
                            .font(RidgitsTypography.body(13))
                            .foregroundStyle(RidgitsColors.textPrimary)
                        Text("Date: \(signedAt.formatted(date: .long, time: .omitted))")
                            .font(RidgitsTypography.body(13))
                            .foregroundStyle(RidgitsColors.textPrimary)
                    }
                    Spacer(minLength: 8)
                    if let signatureURL = current.signatureURL {
                        AsyncImage(url: signatureURL) { image in
                            image.resizable().scaledToFit()
                        } placeholder: {
                            Color.clear
                        }
                        .frame(width: 130, height: 52)
                        .accessibilityLabel("Your signature")
                    }
                }
            } else {
                if !reachedEnd {
                    Text("Read to the last page to sign.")
                        .font(RidgitsTypography.label(13))
                        .foregroundStyle(RidgitsColors.textSecondary)
                }
                RidgitsPrimaryButton(title: "Sign this document", isDisabled: !reachedEnd) {
                    showSignSheet = true
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RidgitsColors.surface)
        .overlay(alignment: .top) { RidgitsFullWidthDivider() }
    }

    private func load() async {
        loadFailed = false
        guard let url = current.fileURL else {
            loadFailed = true
            return
        }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            guard let loaded = PDFDocument(data: data) else {
                loadFailed = true
                return
            }
            pdf = loaded
            if loaded.pageCount <= 1 { reachedEnd = true }
        } catch {
            loadFailed = true
        }
    }
}

/// The signing form: the statement agreed to, the consultant's name, today's date and a drawn signature.
struct SupportSignSheet: View {
    let document: SupportDocumentItem

    @EnvironmentObject private var store: SupportStore
    @Environment(\.dismiss) private var dismiss

    @State private var signedName = ""
    @State private var strokes: [[CGPoint]] = []
    @State private var padSize: CGSize = .zero
    @State private var isSigning = false
    @State private var errorMessage: String?
    @FocusState private var nameFocused: Bool

    private let today = Date()

    private var canSign: Bool {
        signedName.split(separator: " ").count >= 2 && strokes.contains { $0.count > 1 }
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                ScrollView {
                    Text(document.acknowledgement)
                        .font(RidgitsTypography.body(13))
                        .foregroundStyle(RidgitsColors.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 120)

                VStack(alignment: .leading, spacing: 6) {
                    RidgitsFormStyle.fieldLabel("Name", required: true)
                    RidgitsTextField(
                        placeholder: "Your full name",
                        text: $signedName,
                        textContentType: .name,
                        textInputAutocapitalization: .words,
                        autocorrectionDisabled: true
                    )
                    .focused($nameFocused)
                }

                VStack(alignment: .leading, spacing: 6) {
                    RidgitsFormStyle.fieldLabel("Date")
                    Text(today.formatted(date: .long, time: .omitted))
                        .font(RidgitsTypography.body(14))
                        .foregroundStyle(RidgitsColors.textHeadline)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(RidgitsColors.contextBar)
                        .overlay(
                            RoundedRectangle(cornerRadius: RidgitsRadius.md)
                                .stroke(RidgitsColors.border, lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.md))
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        RidgitsFormStyle.fieldLabel("Signature", required: true)
                        Spacer()
                        Button("Clear") { strokes = [] }
                            .font(RidgitsTypography.label(13))
                            .foregroundStyle(RidgitsColors.primaryBlue)
                            .disabled(strokes.isEmpty)
                    }
                    SupportSignaturePad(strokes: $strokes, size: $padSize)
                        .frame(height: 130)
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(RidgitsTypography.caption(12))
                        .foregroundStyle(RidgitsColors.destructive)
                }

                RidgitsPrimaryButton(title: "Sign and submit", isLoading: isSigning, isDisabled: !canSign) {
                    sign()
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .background(RidgitsColors.feedBackground)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Sign")
                        .font(RidgitsTypography.navLabel(15))
                        .foregroundStyle(RidgitsColors.textHeadline)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Cancel") { dismiss() }
                        .font(RidgitsTypography.label(14))
                        .foregroundStyle(RidgitsColors.textHeadline)
                        .disabled(isSigning)
                }
            }
        }
        // Dragging draws the signature, so the sheet must not slide away under the finger.
        .interactiveDismissDisabled()
    }

    private func sign() {
        guard !isSigning, let png = SupportSignaturePad.png(strokes: strokes, size: padSize) else { return }
        isSigning = true
        errorMessage = nil
        nameFocused = false
        Task {
            do {
                try await store.signDocument(document, name: signedName, signaturePNG: png)
                RidgitsHaptics.play(.success)
                dismiss()
            } catch {
                RidgitsHaptics.play(.error)
                errorMessage = (error as? LocalizedError)?.errorDescription ?? "Your signature wasn't saved. Try again."
            }
            isSigning = false
        }
    }
}

/// A box the consultant signs in with a finger.
struct SupportSignaturePad: View {
    @Binding var strokes: [[CGPoint]]
    @Binding var size: CGSize

    @State private var isDrawing = false

    var body: some View {
        GeometryReader { proxy in
            Canvas { context, _ in
                for stroke in strokes {
                    context.stroke(Self.path(for: stroke), with: .color(.black), style: Self.strokeStyle)
                }
            }
            .background(Color.white)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(RidgitsColors.optionBorder)
                    .frame(height: 1)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 26)
            }
            .overlay {
                if strokes.isEmpty {
                    Text("Sign here with your finger")
                        .font(RidgitsTypography.body(13))
                        .foregroundStyle(RidgitsColors.textMuted)
                        .allowsHitTesting(false)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: RidgitsRadius.md))
            .overlay(
                RoundedRectangle(cornerRadius: RidgitsRadius.md)
                    .stroke(RidgitsColors.border, lineWidth: 1)
            )
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        if isDrawing, !strokes.isEmpty {
                            strokes[strokes.count - 1].append(value.location)
                        } else {
                            isDrawing = true
                            strokes.append([value.location])
                        }
                    }
                    .onEnded { _ in isDrawing = false }
            )
            .onAppear { size = proxy.size }
            .onChange(of: proxy.size) { _, newSize in size = newSize }
        }
        .accessibilityLabel("Signature box")
    }

    private static let strokeStyle = StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)

    private static func path(for stroke: [CGPoint]) -> Path {
        var path = Path()
        guard let first = stroke.first else { return path }
        path.move(to: first)
        for point in stroke.dropFirst() { path.addLine(to: point) }
        return path
    }

    /// The drawn signature as a PNG on a white background.
    static func png(strokes: [[CGPoint]], size: CGSize) -> Data? {
        guard size.width > 0, size.height > 0, strokes.contains(where: { $0.count > 1 }) else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).pngData { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor.black.setStroke()
            for stroke in strokes where stroke.count > 1 {
                let path = UIBezierPath()
                path.lineWidth = 2.5
                path.lineCapStyle = .round
                path.lineJoinStyle = .round
                path.move(to: stroke[0])
                for point in stroke.dropFirst() { path.addLine(to: point) }
                path.stroke()
            }
        }
    }
}

private struct SupportPDFView: UIViewRepresentable {
    let document: PDFDocument
    let onReachedEnd: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onReachedEnd: onReachedEnd)
    }

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.backgroundColor = UIColor(red: 0.98, green: 0.98, blue: 0.98, alpha: 1)
        view.document = document
        NotificationCenter.default.addObserver(
            context.coordinator,
            selector: #selector(Coordinator.pageChanged(_:)),
            name: .PDFViewPageChanged,
            object: view
        )
        return view
    }

    func updateUIView(_ uiView: PDFView, context: Context) {}

    static func dismantleUIView(_ uiView: PDFView, coordinator: Coordinator) {
        NotificationCenter.default.removeObserver(coordinator)
    }

    final class Coordinator: NSObject {
        private let onReachedEnd: () -> Void

        init(onReachedEnd: @escaping () -> Void) {
            self.onReachedEnd = onReachedEnd
        }

        @objc func pageChanged(_ notification: Notification) {
            guard let view = notification.object as? PDFView,
                  let document = view.document,
                  let page = view.currentPage else { return }
            if document.index(for: page) >= document.pageCount - 1 {
                onReachedEnd()
            }
        }
    }
}

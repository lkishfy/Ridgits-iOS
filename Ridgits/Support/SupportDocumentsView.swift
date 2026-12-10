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
    @State private var signedName = ""
    @State private var isSigning = false
    @State private var errorMessage: String?
    @FocusState private var nameFocused: Bool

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
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(RidgitsColors.forestGreen)
                    Text("Signed by \(name) on \(signedAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(RidgitsTypography.label(13))
                        .foregroundStyle(RidgitsColors.textHeadline)
                }
            } else if !reachedEnd {
                Text("Read to the last page to sign.")
                    .font(RidgitsTypography.label(13))
                    .foregroundStyle(RidgitsColors.textSecondary)
            } else {
                ScrollView {
                    Text(current.acknowledgement)
                        .font(RidgitsTypography.body(13))
                        .foregroundStyle(RidgitsColors.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 110)

                RidgitsTextField(
                    placeholder: "Type your full name to sign",
                    text: $signedName,
                    textContentType: .name,
                    textInputAutocapitalization: .words,
                    autocorrectionDisabled: true
                )
                .focused($nameFocused)

                if let errorMessage {
                    Text(errorMessage)
                        .font(RidgitsTypography.caption(12))
                        .foregroundStyle(RidgitsColors.destructive)
                }

                RidgitsPrimaryButton(
                    title: "Sign",
                    isLoading: isSigning,
                    isDisabled: !Self.looksLikeFullName(signedName)
                ) {
                    sign()
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RidgitsColors.surface)
        .overlay(alignment: .top) { RidgitsFullWidthDivider() }
    }

    private static func looksLikeFullName(_ text: String) -> Bool {
        text.split(separator: " ").count >= 2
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

    private func sign() {
        guard !isSigning else { return }
        isSigning = true
        errorMessage = nil
        nameFocused = false
        Task {
            do {
                try await store.signDocument(current, name: signedName)
                RidgitsHaptics.play(.success)
            } catch {
                RidgitsHaptics.play(.error)
                errorMessage = (error as? LocalizedError)?.errorDescription ?? "Your signature wasn't saved. Try again."
            }
            isSigning = false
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

import SwiftUI

/// How faces are covered and looked for. Every change shows at once on the
/// picture above.
struct LookPanel: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var store = store
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 8) {
                        Picker(L.cover, selection: $store.mode) {
                            Text(L.modeSolid).tag("solid")
                            Text(L.modePixel).tag("pixel")
                        }
                        .pickerStyle(.segmented)
                        note(store.mode == "pixel" ? L.modePixelHint : L.modeSolidHint)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L.margin).font(.subheadline.weight(.semibold))
                        MarginSlider(padding: $store.padding)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text(L.search).font(.subheadline.weight(.semibold))
                        Picker(L.search, selection: $store.level) {
                            ForEach(Store.levelKeys, id: \.self) { Text(L.levelLabel($0)).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        note(L.levelDescription(store.level))
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
            }
            .scrollBounceBehavior(.basedOnSize)
            .navigationTitle(L.look)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: { Image(systemName: "checkmark") }
                        .accessibilityLabel(L.doneEditing)
                }
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// What leaves, how it stands, and where it goes. Nothing here says that a
/// file is safe: only the user, looking at it, can.
struct ExportPanel: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    /// Close, and go and look at the uncertain ones (true: of every file).
    let check: (Bool) -> Void

    @State private var all = false
    @State private var anyway = false

    private var chosen: [Item] {
        all ? store.items.filter { $0.status != .error } : [store.current].compactMap { $0 }
    }
    private var doubts: Int { chosen.filter { $0.status == .review }.map(\.doubts).reduce(0, +) }
    private var empty: Bool { chosen.contains { $0.status == .noFaces } }
    private var pending: Bool { chosen.contains { !$0.hasPlan } }

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                if store.items.count > 1 {
                    Picker(L.export, selection: $all) {
                        Text(store.current?.kind == .video ? L.thisVideo : L.thisPhoto).tag(false)
                        Text(L.allFiles(store.items.count)).tag(true)
                    }
                    .pickerStyle(.segmented)
                    .disabled(store.isExporting)
                    .onChange(of: all) { _, _ in anyway = false }
                }
                ScrollView {
                    if all { list } else { summary }
                }
                .scrollBounceBehavior(.basedOnSize)
                actions
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
            .navigationTitle(L.export)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel(L.close)
                        .disabled(store.isExporting)
                }
            }
        }
        .interactiveDismissDisabled(store.isExporting)
        // The clean files are ready: this panel makes way for the system's sheet.
        .onChange(of: store.pendingExport?.id) { _, id in if id != nil { dismiss() } }
        .onAppear {
            // With something to look at elsewhere, say so from the start.
            all = store.items.count > 1 && store.items.contains { $0.needsCheck && $0.id != store.currentID }
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 9) {
            if let item = store.current {
                line("viewfinder", .primary, L.covered(item.faces ?? 0)
                     + (item.edits.byHand > 0 ? ", " + L.byHand(item.edits.byHand) : ""))
                line("checkmark", accent, L.metadataRemoved)
                if item.kind == .video, item.hasAudio == true {
                    if store.keepAudio { line("speaker.wave.2", .orange, L.audioStays) }
                    else { line("checkmark", accent, L.audioGone) }
                }
                line("checkmark", accent, L.originalStays)
                Text(item.status == .noFaces ? L.noFaceHint : L.lookAgain)
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 5)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func line(_ symbol: String, _ color: Color, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: symbol).fontWeight(.semibold).foregroundStyle(color).frame(width: 20)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }

    private var list: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(store.items.enumerated()), id: \.element.id) { n, item in
                HStack(spacing: 12) {
                    CoveredThumb(item: item, side: 36)
                    Text(item.kind == .video ? "Video \(n + 1)" : L.photoName(n + 1))
                    Spacer(minLength: 8)
                    Circle().fill(stateColor(item) ?? .gray)
                        .frame(width: 9, height: 9)
                    Text(L.state(item)).foregroundStyle(.secondary)
                }
                .font(.subheadline)
                .accessibilityElement(children: .combine)
            }
            if doubts == 0 || anyway {
                Text(L.lookAgainAll).font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private var actions: some View {
        if store.isExporting {
            let item = store.items.first { $0.status == .exporting && $0.progress > 0 }
            HStack(spacing: 10) {
                ProgressView()
                Text(item.map { L.exporting($0.progress) } ?? L.preparing).monospacedDigit().foregroundStyle(.secondary)
            }
            .frame(minHeight: 52)
        } else if (doubts > 0 || empty) && !anyway {
            VStack(spacing: 2) {
                Button {
                    dismiss()
                    if doubts > 0 { check(all) }
                    else if let id = chosen.first(where: { $0.status == .noFaces })?.id { store.open(id) }
                } label: {
                    Wide(doubts > 0 ? L.checkDoubts(doubts) : L.backToPicture)
                }
                .primaryAction()
                Button(L.exportAnyway) { anyway = true }
                    .frame(minHeight: 44)
            }
        } else {
            HStack(spacing: 10) {
                Button { store.export(chosen.map(\.id), to: .files) } label: { Wide(L.saveToFiles) }
                    .secondaryAction()
                Button { store.export(chosen.map(\.id), to: .share) } label: {
                    Wide(L.share, systemImage: "square.and.arrow.up")
                }
                .primaryAction()
            }
            .disabled(pending)
        }
    }
}

/// The system's own sheet, for the clean files.
struct Outgoing: View {
    @Environment(Store.self) private var store

    var body: some View {
        if let pending = store.pendingExport {
            switch pending.destination {
            case .share:
                ShareSheet(urls: pending.urls) { store.finishExport($0) }
                    .presentationDetents([.medium, .large])
                    .ignoresSafeArea()
            case .files:
                SaveSheet(urls: pending.urls) { store.finishExport($0) }
                    .ignoresSafeArea()
            }
        }
    }
}

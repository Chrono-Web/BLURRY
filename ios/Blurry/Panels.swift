import SwiftUI

/// The page of a panel: a title and one button to close it. In a sheet the
/// navigation bar holds them; inline (iPad) a bar of its own does, because the
/// items of a nested navigation stack end up in the bar of the whole screen.
private struct PanelPage<Content: View>: View {
    @Environment(\.horizontalSizeClass) private var width
    let title: String
    let symbol: String
    let label: String
    /// Done sits on the right, close on the left, as in the system's sheets.
    let trailing: Bool
    var disabled = false
    let close: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        if width == .compact {
            NavigationStack {
                content
                    .navigationTitle(title)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: trailing ? .confirmationAction : .cancellationAction) { button }
                    }
            }
        } else {
            VStack(spacing: 14) {
                Text(title)
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .overlay(alignment: trailing ? .trailing : .leading) {
                        button
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.circle)
                            .controlSize(.large)
                    }
                    .padding(.horizontal, 14)
                    .padding(.top, 14)
                content
            }
        }
    }

    private var button: some View {
        Button(action: close) { Image(systemName: symbol) }
            .accessibilityLabel(label)
            .disabled(disabled)
    }
}

/// How faces are covered and looked for. Every change shows at once on the
/// picture above.
struct LookPanel: View {
    @Environment(Store.self) private var store
    let close: () -> Void

    var body: some View {
        @Bindable var store = store
        PanelPage(title: L.look, symbol: "checkmark", label: L.doneEditing, trailing: true, close: close) {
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
    let close: () -> Void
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
        PanelPage(title: L.export, symbol: "xmark", label: L.close, trailing: false,
                  disabled: store.isExporting, close: close) {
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
        }
        .interactiveDismissDisabled(store.isExporting)
        // The clean files are ready: this panel makes way for the system's sheet.
        .onChange(of: store.pendingExport?.id) { _, id in if id != nil { close() } }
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
                    close()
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

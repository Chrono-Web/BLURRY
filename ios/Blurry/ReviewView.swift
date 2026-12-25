import SwiftUI

/// The one screen of the app: the covered picture, how it stands, the other
/// files, and three tools. Everything already has the recommended values;
/// what is left to the user is to look and, if needed, to tap.
struct ReviewView: View {
    @Environment(Store.self) private var store
    @Environment(\.horizontalSizeClass) private var width
    @State private var panel: Panel?
    @State private var leaving = false
    @State private var photos = false
    @State private var files = false
    @State private var outgoing = false
    @GestureState private var held = false

    private enum Panel: String, Identifiable {
        case look, export
        var id: String { rawValue }
    }

    /// Both panels, so that the picture above keeps its place.
    @ScaledMetric(relativeTo: .body) private var panelHeight: CGFloat = 400

    var body: some View {
        if let item = store.current {
            NavigationStack {
                GeometryReader { geo in
                    // The whole picture stays in sight while a panel is open:
                    // above it, or beside it on a wide screen.
                    let beside = geo.size.width > geo.size.height
                    let stack = beside ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
                    stack {
                        VStack(spacing: 0) {
                            PictureView(item: item, live: panel == nil && !item.busy)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                            if panel == nil {
                                controls(item).frame(maxWidth: 640)
                            }
                        }
                        if let panel {
                            if width == .compact {
                                Color.clear.frame(height: panelHeight)   // the sheet's place
                            } else {
                                content(panel)
                                    .frame(width: beside ? 380 : 520, height: panelHeight + 40)
                                    .background(Color(.secondarySystemBackground))
                                    .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
                                    .padding(16)
                            }
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                }
                .background(Color.black.ignoresSafeArea())
                .toolbar { toolbar(item) }
                .navigationBarTitleDisplayMode(.inline)
            }
            // The system's sheet for the clean files comes when the panel is gone.
            .sheet(item: sheet, onDismiss: { outgoing = store.pendingExport != nil }) { panel in
                content(panel)
                    .environment(store)
                    .tint(.white)
                    .preferredColorScheme(.dark)
                    .presentationDetents([.height(panelHeight), .large])
                    .presentationBackgroundInteraction(.enabled(upThrough: .height(panelHeight)))
                    .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $outgoing, onDismiss: { store.finishExport(false) }) { Outgoing().environment(store) }
            .onChange(of: store.pendingExport?.id) { _, id in
                if id == nil { outgoing = false } else if panel == nil || width != .compact { outgoing = true }
            }
            // An alert: on iOS 26 a confirmation dialog hides "Cancel".
            .alert(L.leaveTitle, isPresented: $leaving) {
                Button(L.leave, role: .destructive) { store.close() }
                Button(L.cancel, role: .cancel) {}
            } message: {
                Text(L.leaveText)
            }
            .addFiles(photos: $photos, files: $files)
        }
    }

    /// On iPhone the panels are sheets; elsewhere they are part of the page.
    private var sheet: Binding<Panel?> {
        Binding(get: { width == .compact ? panel : nil }, set: { if width == .compact { panel = $0 } })
    }

    @ViewBuilder
    private func content(_ panel: Panel) -> some View {
        let close: () -> Void = { withAnimation { self.panel = nil } }
        switch panel {
        case .look: LookPanel(close: close)
        case .export: ExportPanel(close: close) { store.startChecking(all: $0) }
        }
    }

    @ToolbarContentBuilder
    private func toolbar(_ item: Item) -> some ToolbarContent {
        if store.checking != nil {
            ToolbarItem(placement: .topBarLeading) {
                Button { store.stopChecking() } label: { Image(systemName: "xmark") }
                    .accessibilityLabel(L.backToPicture)
            }
            ToolbarItem(placement: .principal) { Text(L.toCheckTitle).font(.headline) }
            if item.doubts > 1 {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L.keepAll) { store.keepAllDoubts() }
                }
            }
        } else {
            ToolbarItem(placement: .topBarLeading) {
                Button { if store.hasUnsaved { leaving = true } else { store.close() } } label: { Image(systemName: "xmark") }
                    .accessibilityLabel(L.close)
                    .disabled(panel != nil)
            }
            ToolbarItem(placement: .principal) {
                let p = store.position
                Text(p.total > 1 ? L.position(p.index, p.total) : "Blurry").font(.headline).monospacedDigit()
            }
            ToolbarItem(placement: .topBarTrailing) { exportButton(item) }
        }
    }

    /// White when the file is ready to go, plain while something asks for a look.
    @ViewBuilder
    private func exportButton(_ item: Item) -> some View {
        let button = Button(L.export) {
            store.stopPlaying()
            store.selection = nil
            withAnimation { panel = .export }
        }
        .fontWeight(.semibold)
        .disabled(!item.analysed || panel != nil || store.isExporting)
        if item.needsCheck || !item.analysed {
            button
        } else {
            button.buttonStyle(.borderedProminent).foregroundStyle(.black)
        }
    }

    // MARK: below the picture

    @ViewBuilder
    private func controls(_ item: Item) -> some View {
        if store.checking != nil {
            question
        } else {
            VStack(spacing: 10) {
                if item.kind == .video, item.analysed { PlayerBar(item: item) }
                StatusRow(item: item)
                if let box = store.selectedBox {
                    BoxActions(item: item, box: box)
                        .frame(minHeight: 120, alignment: .top)
                } else {
                    VStack(spacing: 10) {
                        Filmstrip(photos: $photos, files: $files)
                        tools(item)
                    }
                    .frame(height: 120, alignment: .top)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 4)
        }
    }

    private var question: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(L.isItAFace).font(.title3.weight(.semibold))
                Text(L.isItAFaceHint)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 10) {
                Button { store.answer(isFace: false) } label: { Wide(L.notAFace) }.secondaryAction()
                Button { store.answer(isFace: true) } label: { Wide(L.aFace) }.primaryAction()
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(minHeight: 190, alignment: .top)
    }

    /// System buttons (Liquid Glass on iOS 26).
    private func tools(_ item: Item) -> some View {
        HStack(spacing: 10) {
            Button { store.stopPlaying(); withAnimation { panel = .look } } label: {
                ToolLabel(L.look, "slider.horizontal.3")
            }
            Button {} label: { ToolLabel(L.original, "eye") }
                // Held, not switched on: the uncovered picture cannot be left there.
                // (a gesture state also falls back when the system interrupts).
                .simultaneousGesture(DragGesture(minimumDistance: 0).updating($held) { _, held, _ in held = true })
                .onChange(of: held) { _, now in store.peeking = now }
                .accessibilityHint(L.originalHint)
                .accessibilityAction { store.peeking.toggle() }
            Button { store.undo() } label: { ToolLabel(L.undo, "arrow.uturn.backward") }
                .disabled(!store.canUndo)
        }
        .toolStyle()
        .disabled(!item.analysed)
    }
}

private struct ToolLabel: View {
    let text: String
    let symbol: String

    init(_ text: String, _ symbol: String) {
        self.text = text
        self.symbol = symbol
    }

    var body: some View {
        VStack(spacing: 3) {
            Image(systemName: symbol).font(.body).frame(height: 20)
            Text(text).font(.caption2.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: 36)
    }
}

/// One line on how the file stands. Green: covered. Orange: worth a look.
private struct StatusRow: View {
    @Environment(Store.self) private var store
    let item: Item

    var body: some View {
        HStack(spacing: 10) {
            mark.frame(width: 10)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.callout.weight(.semibold))
                if let detail {
                    Text(detail).font(.footnote).foregroundStyle(.secondary)
                }
            }
            .lineLimit(2)
            .minimumScaleFactor(0.85)
            .monospacedDigit()
            Spacer(minLength: 0)
            trailing
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private var mark: some View {
        switch item.status {
        case .waiting, .analyzing, .exporting: ProgressView().controlSize(.mini)
        case .error: Circle().fill(.red).frame(width: 9, height: 9)
        case .review, .noFaces: Circle().fill(.orange).frame(width: 9, height: 9)
        case .ready: Circle().fill(accent).frame(width: 9, height: 9)
        case .exported: Image(systemName: "checkmark").font(.footnote.bold()).foregroundStyle(accent)
        }
    }

    private var title: String {
        switch item.status {
        case .waiting: L.waiting
        case .analyzing: item.kind == .video ? L.analyzing(item.progress) : L.analyzing
        case .review: L.toCheck(item.doubts)
        case .ready: item.edits == Edits() ? L.seeAFace : L.covered(item.faces ?? 0)
        case .noFaces: L.noFaceFound
        case .exporting: item.kind == .video ? L.exporting(item.progress) : L.preparing
        case .exported: item.exportedAs ?? L.saved
        case .error: L.failed
        }
    }

    private var detail: String? {
        if let notice = store.notice { return notice }
        switch item.status {
        case .review: return L.covered(item.faces ?? 0)
        case .ready:
            if item.edits == Edits() { return L.covered(item.faces ?? 0) }
            return item.edits.byHand > 0 ? L.byHand(item.edits.byHand) : nil
        case .noFaces: return L.noFaceHint
        case .exported: return item.outputName
        case .error: return item.error
        default: return nil
        }
    }

    @ViewBuilder
    private var trailing: some View {
        if item.status == .error {
            Button(L.retry) { store.retry() }.buttonStyle(.bordered)
        } else if item.status == .review {
            Button(L.check) { store.startChecking(all: false) }.buttonStyle(.bordered)
        } else if item.kind == .video, item.hasAudio == true {
            Toggle(L.removeAudio, isOn: Binding(get: { !store.keepAudio }, set: { store.keepAudio = !$0 }))
                .font(.footnote.weight(.medium))
                .fixedSize()
                .tint(Color(white: 0.45))   // green only means "covered"
                .disabled(item.busy)
        }
    }
}

/// What can be done to the picked box.
private struct BoxActions: View {
    @Environment(Store.self) private var store
    let item: Item
    let box: EditBox

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(hint).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
            // A row of their own: four in a row cut the words on iPhone.
            if case let .manual(j) = box.owner {
                HStack(spacing: 10) {
                    Button { store.setRange(j, start: true) } label: { Wide(L.startHere) }
                    Button { store.setRange(j, start: false) } label: { Wide(L.endHere) }
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)
            }
            HStack(spacing: 10) {
                Button { store.removeBox(box) } label: { Wide(L.uncover) }
                Button { store.selection = nil } label: { Wide(L.doneEditing) }.primaryAction()
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .secondaryAction()
        }
    }

    private var hint: String {
        switch box.owner {
        case .track: return L.trackHint
        case .manual:
            guard let a = box.start, let b = box.end else { return L.boxHint }
            // The end is the end of the last covered frame.
            return L.span(clock(a, fps: item.fps), clock(b + 1, fps: item.fps))
        default: return L.boxHint
        }
    }
}

/// Every file of the session, covered in its thumbnail too, with its state.
private struct Filmstrip: View {
    @Environment(Store.self) private var store
    @Binding var photos: Bool
    @Binding var files: Bool

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: 12) {
                    ForEach(Array(store.items.enumerated()), id: \.element.id) { n, item in
                        thumb(item, n)
                    }
                    Menu {
                        Button { photos = true } label: { Label(L.choosePhotos, systemImage: "photo.on.rectangle") }
                        Button { files = true } label: { Label(L.chooseFiles, systemImage: "folder") }
                    } label: {
                        Group {
                            if store.loading { ProgressView() } else { Image(systemName: "plus").font(.title3) }
                        }
                        .frame(width: 48, height: 48)
                        .background(Color(.secondarySystemFill), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .disabled(store.loading)
                    .accessibilityLabel(L.addFiles)
                }
                .padding(.horizontal, 4)
                .frame(height: 58)
            }
            .scrollIndicators(.hidden)
            .onChange(of: store.currentID) { _, id in withAnimation { reader.scrollTo(id) } }
        }
    }

    private func thumb(_ item: Item, _ n: Int) -> some View {
        let current = item.id == store.currentID
        return Button { store.open(item.id) } label: {
            CoveredThumb(item: item, side: 48)
                .opacity(current ? 1 : 0.7)
                .padding(3)
                .overlay {
                    if current { RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(.white, lineWidth: 2) }
                }
                .overlay(alignment: .topTrailing) {
                    if let c = stateColor(item) {
                        Circle().fill(c).frame(width: 11, height: 11)
                            .overlay(Circle().stroke(.black, lineWidth: 2).padding(-1))
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L.fileLabel(n + 1, state: L.state(item)))
        .accessibilityAddTraits(current ? .isSelected : [])
        .contextMenu {
            Button(role: .destructive) { store.remove([item.id]) } label: { Label(L.removeFile, systemImage: "trash") }
        }
    }
}

/// Green: covered. Orange: worth a look.
func stateColor(_ item: Item) -> Color? {
    switch item.status {
    case .review, .noFaces: .orange
    case .ready, .exported: accent
    case .error: .red
    default: nil
    }
}

/// The thumbnail with its faces blacked out: nothing uncovered on screen.
struct CoveredThumb: View {
    @Environment(Store.self) private var store
    let item: Item
    let side: CGFloat

    var body: some View {
        Group {
            if let thumb = item.thumb, let size = item.size {
                Canvas { ctx, frame in
                    let s = max(frame.width / size.width, frame.height / size.height)
                    let x = (frame.width - size.width * s) / 2, y = (frame.height - size.height * s) / 2
                    ctx.draw(Image(decorative: thumb, scale: 1),
                             in: CGRect(x: x, y: y, width: size.width * s, height: size.height * s))
                    for r in item.thumbBoxes {
                        let pad = max(r.width, r.height) * store.padding
                        let c = r.insetBy(dx: -pad, dy: -pad)
                        ctx.fill(Path(CGRect(x: x + c.minX * s, y: y + c.minY * s, width: c.width * s, height: c.height * s)),
                                 with: .color(.black))
                    }
                }
            } else {
                Color(.secondarySystemFill)
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: side / 5, style: .continuous))
    }
}

/// Video: play/pause, a timeline to drag with the covered stretches in green,
/// and the time.
struct PlayerBar: View {
    @Environment(Store.self) private var store
    let item: Item

    var body: some View {
        let position = item.index ?? 0
        HStack(spacing: 12) {
            Button {
                store.playing ? store.stopPlaying() : store.play()
            } label: {
                Image(systemName: store.playing ? "pause.fill" : "play.fill").frame(width: 22, height: 22)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.circle)
            .foregroundStyle(.black)
            .disabled(item.busy)
            .accessibilityLabel(store.playing ? L.pause : L.play)
            Timeline(frameCount: item.frameCount, ranges: item.coveredRanges, position: position) {
                store.seek(to: $0)
            }
            Text("\(clock(position, fps: item.fps)) / \(clock(item.frameCount, fps: item.fps))")
                .font(.footnote.monospacedDigit())
                .foregroundStyle(.secondary)
                .fixedSize()
        }
    }
}

func clock(_ frame: Int, fps: Double) -> String {
    let seconds = Int(Double(frame) / max(fps, 1))
    return String(format: "%d:%02d", seconds / 60, seconds % 60)
}

struct Timeline: View {
    let frameCount: Int
    let ranges: [ClosedRange<Int>]
    let position: Int
    let seek: (Int) -> Void

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let total = CGFloat(max(frameCount - 1, 1))
            let x = { (f: Int) in w * CGFloat(f) / total }
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.25)).frame(height: 6)
                ForEach(ranges, id: \.lowerBound) { r in
                    Capsule()
                        .fill(accent)
                        .frame(width: max(6, x(r.upperBound) - x(r.lowerBound)), height: 6)
                        .offset(x: min(x(r.lowerBound), w - 6))
                }
                Capsule()
                    .fill(Color.white)
                    .frame(width: 4, height: 26)
                    .shadow(color: .black.opacity(0.5), radius: 2)
                    .offset(x: min(max(0, x(position) - 2), w - 4))
            }
            .frame(height: geo.size.height)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                seek(Int((max(0, min(v.location.x, w)) / max(w, 1) * total).rounded()))
            })
        }
        .frame(height: 44)
        .accessibilityElement()
        .accessibilityLabel(L.position)
        .accessibilityValue("\(position + 1) / \(frameCount)")
        .accessibilityAdjustableAction { direction in
            let step = max(1, frameCount / 20)
            switch direction {
            case .increment: seek(min(frameCount - 1, position + step))
            case .decrement: seek(max(0, position - step))
            @unknown default: break
            }
        }
    }
}

import BlurryKit
import SwiftUI

/// The file as it will be exported, as large as the screen allows, with its
/// boxes always live. A still tap covers a face or picks a box; two fingers
/// zoom; one finger moves the zoomed picture, or the picked box.
struct PictureView: View {
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let item: Item
    /// False while a sheet is open: the picture can only be looked at.
    var live = true

    /// Zoom and position, relative to the fitted picture.
    @State private var zoom = Zoom()
    @State private var zoomStart: Zoom?
    @State private var drag: Drag?
    @State private var draft: CGRect?
    @State private var pinching = false

    private enum Drag {
        case pan(CGSize)
        case move(EditBox, CGRect)
        case resize(EditBox, CGPoint)   // the corner that stays
        case ignore
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if let image = store.preview {
                    let fit = fitted(CGSize(width: image.width, height: image.height), in: geo.size)
                    Image(decorative: image, scale: 1)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: fit.width * zoom.scale, height: fit.height * zoom.scale)
                        .overlay { overlay(fit) }
                        .offset(zoom.offset)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .contentShape(Rectangle())
                        .gesture(gestures(fit, in: geo.size), including: live ? .all : .none)
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel(L.pictureLabel(item.faces ?? 0))
                        .accessibilityAction(named: L.addBoxHere) { addInTheMiddle(fit) }
                        // Boxes are numbered by position: follow the area, not its name.
                        .onChange(of: Focus(rect: checked?.rect, view: geo.size), initial: true) { _, _ in
                            focus(fit, in: geo.size)
                        }
                } else {
                    working
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .onChange(of: item.id) { _, _ in zoom = Zoom() }
    }

    private struct Focus: Equatable {
        var rect: CGRect?
        var view: CGSize
    }

    private var checked: EditBox? { store.boxes.first { $0.id == store.checking } }

    private var motion: Animation? { reduceMotion ? nil : .smooth(duration: 0.3) }

    /// Before the first covered picture: never the uncovered one.
    private var working: some View {
        VStack(spacing: 12) {
            if item.status == .error {
                Image(systemName: "exclamationmark.triangle").font(.largeTitle).foregroundStyle(.secondary)
            } else {
                ProgressView()
                Text(item.kind == .video && item.status == .analyzing ? L.analyzing(item.progress) : L.analyzing)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }

    // MARK: boxes

    @ViewBuilder
    private func overlay(_ fit: CGSize) -> some View {
        if let size = item.size, !store.peeking, !store.playing {
            let s = fit.width * zoom.scale / max(size.width, 1)
            ZStack(alignment: .topLeading) {
                ForEach(store.boxes) { box in
                    BoxShape(box: box, rect: scaled(covered(shownRect(box), size), s),
                             selected: live && (box.id == store.selection || box.id == store.checking))
                        .accessibilityElement()
                        .accessibilityLabel(box.uncertain ? L.uncertainBox : L.coveredBox)
                        .accessibilityAction(named: L.uncover) { store.removeBox(box) }
                        .accessibilityAction(named: L.widen) { widen(box, size) }
                }
                if store.showTapHint, live, item.analysed, store.checking == nil {
                    TapHint().position(x: fit.width * zoom.scale / 2, y: fit.height * zoom.scale * 0.72)
                }
            }
            .frame(width: fit.width * zoom.scale, height: fit.height * zoom.scale, alignment: .topLeading)
        }
    }

    private func shownRect(_ box: EditBox) -> CGRect {
        switch drag {
        case let .move(b, _) where b.id == box.id: draft ?? box.rect
        case let .resize(b, _) where b.id == box.id: draft ?? box.rect
        default: box.rect
        }
    }

    /// What is really covered: the box grown by the margin (Redact.paddedRect).
    private func covered(_ r: CGRect, _ size: CGSize) -> CGRect {
        let pad = CGFloat(Int(max(r.width, r.height) * store.padding))
        return r.insetBy(dx: -pad, dy: -pad).intersection(CGRect(origin: .zero, size: size))
    }

    private func scaled(_ r: CGRect, _ s: CGFloat) -> CGRect {
        CGRect(x: r.minX * s, y: r.minY * s, width: r.width * s, height: r.height * s)
    }

    private func widen(_ box: EditBox, _ size: CGSize) {
        guard box.movable else { return }
        let r = box.rect.insetBy(dx: -box.rect.width * 0.15, dy: -box.rect.height * 0.15)
        store.moveBox(box, to: r.intersection(CGRect(origin: .zero, size: size)))
    }

    // MARK: gestures

    private func gestures(_ fit: CGSize, in view: CGSize) -> some Gesture {
        let pinch = MagnifyGesture()
            .onChanged { v in
                pinching = true
                drag = .ignore
                draft = nil
                let start = zoomStart ?? zoom
                zoomStart = start
                // The point between the fingers stays under them.
                let anchor = CGPoint(x: v.startLocation.x - view.width / 2, y: v.startLocation.y - view.height / 2)
                let scale = min(8, max(0.8, start.scale * v.magnification))
                let k = scale / start.scale
                zoom = Zoom(scale: scale, offset: CGSize(width: anchor.x - (anchor.x - start.offset.width) * k,
                                                         height: anchor.y - (anchor.y - start.offset.height) * k))
            }
            .onEnded { _ in
                pinching = false
                zoomStart = nil
                withAnimation(motion) { zoom = zoom.settled(fit, in: view) }
            }
        let move = DragGesture(minimumDistance: 10)
            .onChanged { v in if !pinching { dragged(v, fit, in: view) } }
            .onEnded { v in endDrag(fit, in: view) }
        // A tap is a finger that stays still: the drag starts at 10 points.
        let tap = SpatialTapGesture()
            .onEnded { v in
                guard !pinching, let size = item.size else { return }
                let s = fit.width * zoom.scale / max(size.width, 1)
                let p = point(v.location, fit, in: view)
                guard CGRect(origin: .zero, size: size).contains(p) else { return }
                store.showTapHint = false
                store.tap(p, reach: 22 / s)
            }
        return move.simultaneously(with: pinch).simultaneously(with: tap)
    }

    /// From the view to the file's own pixels.
    private func point(_ p: CGPoint, _ fit: CGSize, in view: CGSize) -> CGPoint {
        let w = fit.width * zoom.scale, h = fit.height * zoom.scale
        let s = w / max(item.size?.width ?? 1, 1)
        return CGPoint(x: (p.x - view.width / 2 - zoom.offset.width + w / 2) / s,
                       y: (p.y - view.height / 2 - zoom.offset.height + h / 2) / s)
    }

    private func dragged(_ v: DragGesture.Value, _ fit: CGSize, in view: CGSize) {
        guard let size = item.size else { return }
        let now = point(v.location, fit, in: view)
        let start = drag == nil ? point(v.startLocation, fit, in: view) : .zero
        if drag == nil { drag = begin(at: start, reach: 22 / (fit.width * zoom.scale / max(size.width, 1)), size) }
        let s = fit.width * zoom.scale / max(size.width, 1)
        switch drag {
        case let .pan(offset):
            zoom.offset = CGSize(width: offset.width + v.translation.width, height: offset.height + v.translation.height)
        case let .move(_, r):
            var m = r.offsetBy(dx: v.translation.width / s, dy: v.translation.height / s)
            m.origin.x = min(max(0, m.minX), size.width - m.width)
            m.origin.y = min(max(0, m.minY), size.height - m.height)
            draft = m
        case let .resize(_, fixed):
            // The corners on screen are those of the covered area: take the margin off.
            let outer = CGRect(x: fixed.x, y: fixed.y, width: now.x - fixed.x, height: now.y - fixed.y)
                .standardized.intersection(CGRect(origin: .zero, size: size))
            let long = max(outer.width, outer.height)
            let pad = store.padding * long / (1 + 2 * store.padding)
            let inner = outer.insetBy(dx: min(pad, outer.width / 2 - 2), dy: min(pad, outer.height / 2 - 2))
            if !inner.isNull, inner.width >= 4, inner.height >= 4 { draft = inner }
        case .ignore, nil:
            break
        }
    }

    private func begin(at p: CGPoint, reach: CGFloat, _ size: CGSize) -> Drag {
        if let box = store.selectedBox, box.movable {
            let r = covered(box.rect, size)
            let corners = [(CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY)),
                           (CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.minX, y: r.maxY)),
                           (CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.maxX, y: r.minY)),
                           (CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.minY))]
            let near = corners.min { hypot($0.0.x - p.x, $0.0.y - p.y) < hypot($1.0.x - p.x, $1.0.y - p.y) }!
            // On a small box the middle still moves it.
            let grab = min(reach, max(r.width, r.height) / 3 + reach / 2)
            if abs(near.0.x - p.x) < grab, abs(near.0.y - p.y) < grab, !r.insetBy(dx: r.width / 3, dy: r.height / 3).contains(p) {
                return .resize(box, near.1)
            }
            if r.contains(p) { return .move(box, box.rect) }
        }
        return zoom.scale > 1 ? .pan(zoom.offset) : .ignore
    }

    private func endDrag(_ fit: CGSize, in view: CGSize) {
        defer { drag = nil; draft = nil }
        switch drag {
        case let .move(box, _), let .resize(box, _):
            if let d = draft, d != box.rect { store.moveBox(box, to: d) }
        case .pan:
            withAnimation(motion) { zoom = zoom.settled(fit, in: view) }
        case .ignore, nil:
            break
        }
    }

    /// An uncertain box is looked at closely; afterwards the whole picture again.
    private func focus(_ fit: CGSize, in view: CGSize) {
        guard let box = checked, let size = item.size else {
            return withAnimation(motion) { zoom = Zoom() }
        }
        let base = fit.width / max(size.width, 1)
        let r = scaled(covered(box.rect, size), base)
        let scale = min(8, max(1, min(view.width, view.height) * 0.3 / max(r.width, r.height, 1)))
        let offset = CGSize(width: (fit.width / 2 - r.midX) * scale, height: (fit.height / 2 - r.midY) * scale)
        withAnimation(motion) { zoom = Zoom(scale: scale, offset: offset).settled(fit, in: view) }
    }

    private func addInTheMiddle(_ fit: CGSize) {
        guard let size = item.size else { return }
        let s = fit.width * zoom.scale / max(size.width, 1)
        store.addBox(around: CGPoint(x: min(max(0, size.width / 2 - zoom.offset.width / s), size.width),
                                     y: min(max(0, size.height / 2 - zoom.offset.height / s), size.height)))
    }

    private func fitted(_ image: CGSize, in view: CGSize) -> CGSize {
        let s = min(view.width / max(image.width, 1), view.height / max(image.height, 1))
        return CGSize(width: image.width * s, height: image.height * s)
    }
}

struct Zoom: Equatable {
    var scale: CGFloat = 1
    var offset: CGSize = .zero

    /// Never smaller than fitted, never past the edges.
    func settled(_ fit: CGSize, in view: CGSize) -> Zoom {
        let s = max(1, scale)
        let mx = max(0, (fit.width * s - view.width) / 2), my = max(0, (fit.height * s - view.height) / 2)
        return Zoom(scale: s, offset: CGSize(width: min(mx, max(-mx, offset.width)),
                                             height: min(my, max(-my, offset.height))))
    }
}

/// The edge of a covered area: a hairline, because black on a dark picture
/// does not show (it is never in the exported file); orange when uncertain;
/// white with handles when picked.
struct BoxShape: View {
    let box: EditBox
    let rect: CGRect
    let selected: Bool

    var body: some View {
        let color: Color = box.uncertain ? .orange : .white
        ZStack(alignment: .topLeading) {
            Rectangle()
                .strokeBorder(color.opacity(box.uncertain || selected ? 1 : 0.7), lineWidth: box.uncertain ? 4 : selected ? 2 : 1)
                .frame(width: rect.width, height: rect.height)
            if selected && box.movable && !box.uncertain {
                ForEach(0..<4, id: \.self) { k in
                    Circle()
                        .fill(Color.white)
                        .overlay(Circle().stroke(Color.black.opacity(0.35), lineWidth: 0.5))
                        .frame(width: 12, height: 12)
                        .offset(x: (k % 2 == 0 ? 0 : rect.width) - 6, y: (k < 2 ? 0 : rect.height) - 6)
                }
            }
        }
        .offset(x: rect.minX, y: rect.minY)
        .allowsHitTesting(false)
    }
}

/// On the first picture, once: a finger taps and a box appears.
private struct TapHint: View {
    @Environment(Store.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var down = false
    @State private var boxed = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6)
                .strokeBorder(.white, style: StrokeStyle(lineWidth: 2.5, dash: [7, 5]))
                .frame(width: 64, height: 64)
                .opacity(boxed || reduceMotion ? 1 : 0)
            Circle()
                .fill(.white.opacity(0.55))
                .overlay(Circle().stroke(.white, lineWidth: 2))
                .frame(width: 36, height: 36)
                .shadow(color: .black.opacity(0.5), radius: 5)
                .scaleEffect(down && !reduceMotion ? 0.8 : 1)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            if !reduceMotion {
                try? await Task.sleep(for: .milliseconds(500))
                withAnimation(.easeInOut(duration: 0.25)) { down = true }
                try? await Task.sleep(for: .milliseconds(250))
                withAnimation(.easeOut(duration: 0.25)) { down = false; boxed = true }
            }
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.3)) { store.showTapHint = false }
        }
    }
}

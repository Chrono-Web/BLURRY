import AVFoundation
import BlurryKit
import CoreGraphics
import Observation
import SwiftUI

/// One file. A photo lives in memory only (its bytes, never a path); a video is
/// a copy in the app's temporary folder, deleted when it leaves the queue.
struct Item: Identifiable {
    enum Kind { case image, video }
    enum Status { case waiting, analyzing, ready, review, noFaces, exporting, exported, error }

    let id = UUID()
    let name: String          // shown, and the base of the exported file's name
    let kind: Kind
    let source: Source?       // photo
    let videoURL: URL?        // video
    var status: Status = .waiting
    var progress = 0          // analysis or export, percent
    var edits = Edits()       // corrections by hand
    var undo: [Edits] = []    // the corrections before each change, oldest first
    var faces: Int?
    var thumb: CGImage?
    var thumbBoxes: [CGRect] = []   // what is covered in the thumbnail, in the file's pixels
    var error = ""
    var exportedAs: String?   // "Saved" / "Shared"

    // Photo
    var plans: [String: ImagePlan] = [:]   // one per level, from a single analysis
    var plan: ImagePlan?                   // the one for the chosen level, corrected
    var outFormat: OutFormat?

    // Video
    var videoPlans: [String: VideoPlan] = [:]
    var videoPlan: VideoPlan?
    var pts: [CMTime] = []
    var hasAudio: Bool?
    var index: Int?           // the frame on screen (at first, the one with most faces)
    var bestFrame = 0         // the thumbnail's

    init(name: String, data: Data, ext: String) {
        self.name = name
        kind = .image
        source = Source(id: id, data: data, ext: ext.lowercased())
        videoURL = nil
    }

    init(name: String, video: URL) {
        self.name = name
        kind = .video
        source = nil
        videoURL = video
    }

    var analysed: Bool { [.ready, .review, .noFaces, .exported].contains(status) }
    var busy: Bool { status == .analyzing || status == .exporting }
    var hasPlan: Bool { plan != nil || videoPlan != nil }
    var frameCount: Int { videoPlan?.frameCount ?? 0 }

    /// The file's own size, in which the boxes are expressed.
    var size: CGSize? {
        if let p = plan { return CGSize(width: p.width, height: p.height) }
        if let v = videoPlan { return CGSize(width: v.width, height: v.height) }
        return nil
    }

    /// Covered, but the detector is not sure: how many boxes (or tracks) to look at.
    var doubts: Int {
        if let v = videoPlan { return Set(v.flags.compactMap(\.track)).count }
        return Set(plan?.flags.compactMap(\.box) ?? []).count
    }

    /// Exporting it deserves a look first.
    var needsCheck: Bool { status == .review || status == .noFaces }
    var fps: Double { videoPlan?.fps ?? 30 }

    /// `<name>_blurry.<ext>`, as in the Mac app.
    var outputName: String {
        let stem = (name as NSString).deletingPathExtension
        return stem + "_blurry." + (kind == .video ? "mp4" : outFormat?.ext ?? "jpg")
    }

    /// Video: the stretches of time where something is covered, for the timeline.
    var coveredRanges: [ClosedRange<Int>] {
        guard let plan = videoPlan else { return [] }
        var ranges: [ClosedRange<Int>] = []
        for t in plan.tracks where t.enabled { ranges.append(t.first...t.last) }
        for m in plan.manual where m.start <= m.end { ranges.append(m.start...m.end) }
        return ranges.sorted { $0.lowerBound < $1.lowerBound }.reduce(into: []) { out, r in
            if let last = out.last, r.lowerBound <= last.upperBound + 1 {
                out[out.count - 1] = last.lowerBound...max(last.upperBound, r.upperBound)
            } else {
                out.append(r)
            }
        }
    }
}

/// Clean files ready to leave the app, waiting for the sheet that takes them.
struct PendingExport: Identifiable {
    enum Destination { case files, share }
    let id = UUID()
    let destination: Destination
    let files: [(item: UUID, url: URL)]   // in the app's temporary folder, removed when the sheet closes
    var urls: [URL] { files.map(\.url) }
}

@Observable
@MainActor
final class Store {
    static let levelKeys = Levels.shared.levels.map(\.name)

    var items: [Item] = []
    var notice: String?
    var fatal: String?   // the model is missing or altered (R5): nothing works

    var currentID: UUID? { didSet { if currentID != oldValue { enterFile() } } }
    var preview: CGImage?
    var previewStale = false
    var playing = false
    var pendingExport: PendingExport?
    var loading = false   // files on their way in from a picker

    /// The boxes of the picture on screen, always live: no editing mode.
    var boxes: [EditBox] = []
    var selection: String?
    /// The uncertain box being looked at, shown uncovered to decide.
    var checking: String? { didSet { if checking != oldValue { refreshPreview() } } }
    @ObservationIgnored private var checkingAll = false
    /// The original, for as long as the button is held.
    var peeking = false {
        didSet {
            guard peeking != oldValue else { return }
            stopPlaying()
            refreshPreview()
        }
    }

    // Settings kept between sessions (R2 allows exactly these); audio is off at
    // every start, as on the Mac.
    var level: String {
        didSet { if level != oldValue { defaults.set(level, forKey: "level"); applyLevel() } }
    }
    var mode: String { didSet { defaults.set(mode, forKey: "mode"); settingsChanged() } }
    var padding: Double {
        didSet { defaults.set((padding * 100).rounded() / 100, forKey: "padding"); settingsChanged() }
    }
    var keepAudio = false { didSet { settingsChanged() } }

    // Introduction: only the "onboarded" flag is kept.
    var onboarded: Bool { didSet { defaults.set(onboarded, forKey: "onboarded") } }
    var showWelcome: Bool
    /// Show once, on the first picture, that a face is covered by tapping it.
    var showTapHint: Bool

    func finishOnboarding() {
        showWelcome = false
        onboarded = true
    }

    func restartOnboarding() {
        onboarded = false
        showWelcome = true
        showTapHint = true
        defaults.removeObject(forKey: "onboarded")
    }

    /// False while the app is in the background. Work goes on there only if
    /// iOS grants it (BackgroundWork, iOS 26), with detection on the CPU.
    var active = true {
        didSet {
            guard active && !oldValue else { return }
            engine.inBackground.set(false)
            pump()
        }
    }

    @ObservationIgnored let engine = Engine()
    @ObservationIgnored let background = BackgroundWork()
    @ObservationIgnored private var batchDone = 0
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var analysis: (id: UUID, task: Task<Void, Never>)?
    @ObservationIgnored private var exporting: (ids: Set<UUID>, now: UUID, task: Task<Void, Never>, cancel: CancelFlag)?
    @ObservationIgnored private var playTask: Task<Void, Never>?
    @ObservationIgnored private var previewInFlight = false
    @ObservationIgnored private var previewAgain = false
    @ObservationIgnored private var photoCount = 0
    @ObservationIgnored private var videoCount = 0

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let l = defaults.string(forKey: "level") ?? ""
        level = Self.levelKeys.contains(l) ? l : Levels.shared.defaultLevel
        let m = defaults.string(forKey: "mode") ?? ""
        mode = CoverMode(rawValue: m) != nil ? m : Levels.shared.defaultMode
        let p = (defaults.object(forKey: "padding") as? NSNumber)?.doubleValue ?? Levels.shared.defaultPadding
        padding = (0...1).contains(p) ? p : Levels.shared.defaultPadding
        let seen = defaults.bool(forKey: "onboarded")
        onboarded = seen
        showWelcome = !seen
        showTapHint = !seen
        Task { [engine] in
            do { try await engine.prepare() } catch { await MainActor.run { self.fatal = "\(error)" } }
        }
        background.onExpire = { [weak self] in
            guard let self, !self.active else { return }
            self.stopWork()
        }
    }

    var current: Item? { currentID.flatMap { id in items.first { $0.id == id } } }

    var settings: Settings {
        Settings(level: level, mode: CoverMode(rawValue: mode) ?? .solid, padding: padding, keepAudio: keepAudio)
    }

    var position: (index: Int, total: Int) {
        ((items.firstIndex { $0.id == currentID } ?? 0) + 1, items.count)
    }

    var isExporting: Bool { items.contains { $0.status == .exporting } }

    /// Files not yet saved or shared: leaving loses them.
    var hasUnsaved: Bool { items.contains { $0.status != .exported && $0.status != .error } }

    // MARK: adding, opening, removing

    /// Photos read into memory by a picker or "Open in". `name` is nil for
    /// photos from the library, which get "Photo 1", "Photo 2"...
    func add(_ files: [(name: String?, ext: String, data: Data)]) {
        var first: UUID?
        var skippedCount = 0
        for f in files {
            guard ImageIn.extensions.contains(f.ext.lowercased()) else {
                skippedCount += 1
                continue
            }
            let name: String
            if let n = f.name {
                name = n
            } else {
                photoCount += 1
                name = L.photoName(photoCount) + "." + f.ext.lowercased()
            }
            let item = Item(name: name, data: f.data, ext: f.ext)
            items.append(item)
            first = first ?? item.id
        }
        notice = skippedCount > 0 ? L.skipped(skippedCount) : nil
        if currentID == nil, let first { currentID = first }
        pump()
    }

    /// Videos already copied into the app's temporary folder (Videos.copy).
    func addVideos(_ files: [(name: String?, url: URL)]) {
        var first: UUID?
        for f in files {
            let name: String
            if let n = f.name {
                name = n
            } else {
                videoCount += 1
                name = L.videoName(videoCount) + "." + f.url.pathExtension.lowercased()
            }
            let item = Item(name: name, video: f.url)
            items.append(item)
            first = first ?? item.id
        }
        if currentID == nil, let first { currentID = first }
        pump()
    }

    func remove(_ ids: Set<UUID>) {
        if let a = analysis, ids.contains(a.id) { a.task.cancel() }
        if let e = exporting, !e.ids.isDisjoint(with: ids) { e.cancel.set(); e.task.cancel() }
        let left = items.filter { !ids.contains($0.id) }
        for item in items where ids.contains(item.id) {
            if let url = item.videoURL { Videos.discard(url) }
        }
        if let id = currentID, ids.contains(id) { currentID = left.first?.id }
        items = left
        for id in ids { Task { await engine.forget(id) } }
    }

    /// Back to the first screen: the session's files are let go.
    func close() { remove(Set(items.map(\.id))) }

    func open(_ id: UUID) {
        notice = nil
        currentID = id
    }

    private func enterFile() {
        stopPlaying()
        selection = nil
        checking = nil
        peeking = false
        preview = nil
        boxes = current.map { boxes(of: $0) } ?? []
        refreshPreview()
        pump()
    }

    private func index(of id: UUID) -> Int? { items.firstIndex { $0.id == id } }

    // MARK: analysis, one file at a time

    private func pump() {
        defer { reportWork() }
        guard active || background.granted, analysis == nil, fatal == nil else { return }
        let waiting = items.filter { $0.status == .waiting }
        guard let next = waiting.first(where: { $0.id == currentID }) ?? waiting.first,
              let i = index(of: next.id) else { return }
        items[i].status = .analyzing
        items[i].progress = 0
        let id = next.id
        let task: Task<Void, Never>
        if let url = next.videoURL {
            task = Task { await analyzeVideo(id, url) }
        } else if let source = next.source {
            task = Task { await analyzePhoto(id, source) }
        } else {
            return
        }
        analysis = (id, task)
    }

    private func analyzePhoto(_ id: UUID, _ source: Source) async {
        let result: Result<Analysis, Error>
        do { result = .success(try await engine.analyze(source)) } catch { result = .failure(error) }
        finishAnalysis(id) { i in
            let a = try result.get()
            items[i].plans = a.plans
            items[i].outFormat = a.outFormat
            items[i].thumb = a.thumb
        }
    }

    private func analyzeVideo(_ id: UUID, _ url: URL) async {
        let result: Result<VideoAnalysis, Error>
        do {
            result = .success(try await engine.analyzeVideo(url) { pct in
                Task { @MainActor in
                    if let i = self.index(of: id), self.items[i].status == .analyzing, self.items[i].progress != pct {
                        self.items[i].progress = pct
                        self.reportWork()
                    }
                }
            })
        } catch {
            result = .failure(error)
        }
        finishAnalysis(id) { i in
            let a = try result.get()
            items[i].videoPlans = a.plans
            items[i].pts = a.pts
            items[i].hasAudio = a.info.hasAudio
            items[i].index = a.bestFrame
            items[i].bestFrame = a.bestFrame
            items[i].thumb = a.thumb
        }
    }

    /// After an analysis: store it, or the error, or (interrupted by the
    /// background or a removal) leave the file waiting.
    private func finishAnalysis(_ id: UUID, _ store: (Int) throws -> Void) {
        analysis = nil
        defer { pump() }
        guard let i = index(of: id) else { return }
        do {
            try store(i)
            batchDone += 1
            rebuild(i)
            if id == currentID { refreshPreview() }
        } catch is CancellationError {
            items[i].status = .waiting
        } catch {
            if active || background.granted {
                fail(i, error)
                batchDone += 1
            } else {
                items[i].status = .waiting
            }
        }
    }

    private func fail(_ i: Int, _ error: Error) {
        items[i].status = .error
        // BlurryKit's errors carry the engine's own messages; anything else, the system's.
        switch error {
        case let e as InputError: items[i].error = e.description
        case let e as ModelIntegrityError: items[i].error = e.description
        case let e as ImageOut.EncodeError: items[i].error = e.description
        case let e as VideoOut.RenderError: items[i].error = e.description
        default: items[i].error = error.localizedDescription
        }
    }

    func retry() {
        guard let id = currentID, let i = index(of: id) else { return }
        items[i].error = ""
        if items[i].plans.isEmpty && items[i].videoPlans.isEmpty { items[i].status = .waiting } else { settle(i) }
        refreshPreview()
        pump()
    }

    /// A new level is instant: every analysed file already has the plan for it.
    private func applyLevel() {
        for i in items.indices where (!items[i].plans.isEmpty || !items[i].videoPlans.isEmpty)
            && items[i].status != .exporting {
            if items[i].status == .exported && items[i].id != currentID { continue }
            rebuild(i)
        }
        refreshPreview()
    }

    private func rebuild(_ i: Int) {
        if items[i].kind == .video {
            items[i].videoPlan = items[i].edits.apply(toVideo: items[i].videoPlans[level])
        } else {
            items[i].plan = items[i].edits.apply(to: items[i].plans[level])
        }
        // Uncertain boxes included: everything is covered until someone says otherwise.
        items[i].thumbBoxes = boxes(of: items[i], at: items[i].bestFrame).map(\.rect)
        settle(i)
        if items[i].id == currentID { boxes = boxes(of: items[i]) }
    }

    private func settingsChanged() {
        if let id = currentID, let i = index(of: id), items[i].status == .exported { settle(i) }
        refreshPreview()
    }

    /// The status after an analysis or a correction.
    private func settle(_ i: Int) {
        let faces: Int, expected: Bool
        if let v = items[i].videoPlan {
            faces = v.tracks.filter(\.enabled).count + v.manual.count
            expected = v.facesExpected
        } else {
            faces = items[i].plan?.boxes.count ?? 0
            expected = items[i].plan?.facesExpected ?? true
        }
        items[i].faces = faces
        items[i].status = expected && faces == 0 ? .noFaces : items[i].doubts > 0 ? .review : .ready
    }

    // MARK: the picture

    /// Coalesced: while one preview is being made, only the latest change follows.
    func refreshPreview() {
        guard let item = current, item.hasPlan else {
            preview = nil
            previewStale = false
            return
        }
        if playing { return }
        previewStale = true
        if previewInFlight {
            previewAgain = true
            return
        }
        previewInFlight = true
        let id = item.id, settings = settings
        // What to leave uncovered: everything while the original is held, or
        // the one box being checked.
        let peek = peeking
        let open = checking.flatMap { c in boxes.first { $0.id == c } }?.owner
        Task {
            var image: CGImage?
            if let url = item.videoURL, var plan = item.videoPlan {
                if peek {
                    plan.tracks = []
                    plan.manual = []
                } else if case let .track(t) = open {
                    plan.setTrackEnabled(t, false)
                }
                image = try? await engine.previewVideo(url, plan: plan, index: item.index ?? 0, pts: item.pts,
                                                       settings: settings)
            } else if let source = item.source, var plan = item.plan {
                if peek {
                    plan.boxes = []
                } else if case let .found(key) = open {
                    plan.boxes.removeAll { $0.source == .auto && Edits.key($0) == key }
                }
                image = try? await engine.preview(source, plan: plan, settings: settings)
            }
            previewInFlight = false
            // A picture asked for before the button was released, or for a
            // file that is gone, is not shown.
            if id == currentID, !playing, peek == peeking, let image { preview = image }
            if previewAgain {
                previewAgain = false
                refreshPreview()
            } else {
                previewStale = false
            }
        }
    }

    /// Video: play the covered result from the playhead (from the start if it
    /// is at the end). Stopping leaves the picture there.
    func play() {
        guard let item = current, let url = item.videoURL, let plan = item.videoPlan, !playing else { return }
        var start = item.index ?? 0
        if start >= plan.frameCount - 1 { start = 0 }
        playing = true
        selection = nil
        let id = item.id, settings = settings, pts = item.pts
        playTask = Task {
            try? await engine.play(url, plan: plan, from: start, pts: pts, settings: settings) { index, image in
                Task { @MainActor in
                    guard self.playing, let i = self.index(of: id) else { return }
                    self.items[i].index = index
                    self.preview = image
                    self.previewStale = false
                }
            }
            guard !Task.isCancelled else { return }
            playing = false
            if let item = current { boxes = boxes(of: item) }
            refreshPreview()
        }
    }

    func stopPlaying() {
        guard playing else { return }
        playing = false
        playTask?.cancel()
        playTask = nil
        if let item = current { boxes = boxes(of: item) }
        refreshPreview()
    }

    /// Video: move the playhead and show that frame.
    func seek(to frame: Int) {
        guard let id = currentID, let i = index(of: id) else { return }
        stopPlaying()
        items[i].index = max(0, min(frame, max(0, items[i].frameCount - 1)))
        boxes = boxes(of: items[i])
        if let s = selection, !boxes.contains(where: { $0.id == s }) { selection = nil }
        refreshPreview()
    }

    // MARK: export

    /// Render the clean files into the app's temporary folder, one after the
    /// other, then hand them to Files or to the share sheet.
    func export(_ ids: [UUID], to destination: PendingExport.Destination) {
        let ids = ids.filter { id in items.contains { $0.id == id && $0.hasPlan && !$0.busy } }
        guard exporting == nil, let first = ids.first else { return }
        stopPlaying()
        for id in ids {
            if let i = index(of: id) {
                items[i].status = .exporting
                items[i].progress = 0
            }
        }
        let settings = settings, flag = CancelFlag()
        let task = Task {
            var done: [(item: UUID, url: URL)] = []
            var now = first
            do {
                for id in ids {
                    now = id
                    exporting?.now = id
                    guard let item = items.first(where: { $0.id == id }) else { continue }
                    let file = try Videos.outputFile(item.outputName)
                    done.append((id, file))
                    try await write(item, to: file, settings: settings, flag: flag)
                }
                exporting = nil
                reportWork()
                pendingExport = PendingExport(destination: destination, files: done)
            } catch {
                exporting = nil
                reportWork()
                for f in done { Videos.discard(f.url) }
                for id in ids { if let i = index(of: id) { settle(i) } }
                if error is CancellationError || flag.isSet {
                    if !ids.allSatisfy({ index(of: $0) == nil }) { notice = L.interrupted }
                } else if let i = index(of: now) {
                    fail(i, error)
                }
            }
        }
        exporting = (Set(ids), first, task, flag)
        reportWork()
    }

    private func write(_ item: Item, to file: URL, settings: Settings, flag: CancelFlag) async throws {
        let id = item.id
        if let url = item.videoURL, let plan = item.videoPlan {
            try await engine.renderVideo(url, to: file, plan: plan, settings: settings, progress: { pct in
                Task { @MainActor in
                    if let i = self.index(of: id), self.items[i].status == .exporting, self.items[i].progress != pct {
                        self.items[i].progress = pct
                        self.reportWork()
                    }
                }
            }, cancelled: { flag.isSet })
        } else if let source = item.source, let plan = item.plan {
            let data = try await engine.render(source, plan: plan, settings: settings)
            if flag.isSet { throw CancellationError() }
            try data.write(to: file, options: .completeFileProtection)
        }
    }

    /// The sheet closed: saved or shared, or cancelled (back to ready).
    func finishExport(_ done: Bool) {
        guard let pending = pendingExport else { return }
        pendingExport = nil
        for f in pending.files {
            Videos.discard(f.url)
            guard let i = index(of: f.item) else { continue }
            settle(i)
            if done {
                items[i].status = .exported
                items[i].exportedAs = pending.destination == .files ? L.saved : L.shared
            }
        }
    }

    // MARK: covering and uncovering by hand

    var selectedBox: EditBox? { boxes.first { $0.id == selection } }

    /// A still finger on the picture, at `p` in the file's pixels. On a box:
    /// an uncertain one is checked, any other selected (or let go). Elsewhere:
    /// that spot is covered. `reach` is half a fingertip in the same pixels.
    func tap(_ p: CGPoint, reach: CGFloat) {
        guard let item = current, item.analysed, !playing, checking == nil else { return }
        let under = boxes.filter { box in
            // Small boxes answer to a whole fingertip.
            let dx = max(0, reach - box.rect.width / 2), dy = max(0, reach - box.rect.height / 2)
            return box.rect.insetBy(dx: -dx, dy: -dy).contains(p)
        }
        if let hit = under.min(by: { distance($0.rect, p) < distance($1.rect, p) }) {
            if hit.uncertain {
                check(hit)
            } else {
                selection = selection == hit.id ? nil : hit.id
            }
            return
        }
        // Video: a track switched off by mistake comes back.
        if let t = trackOff(at: p) { return toggleTrack(t) }
        addBox(around: p)
    }

    private func distance(_ r: CGRect, _ p: CGPoint) -> CGFloat { hypot(r.midX - p.x, r.midY - p.y) }

    private func trackOff(at p: CGPoint) -> Int? {
        guard let item = current, let plan = item.videoPlan else { return nil }
        return plan.tracks.first { t in
            guard !t.enabled, let b = Tracking.coverage(t, extend: plan.extendFrames,
                                                        frameCount: plan.frameCount)[item.index ?? 0] else { return false }
            return CGRect(x: b.x, y: b.y, width: b.w, height: b.h).contains(p)
        }?.id
    }

    /// As large as the other faces, or a fair guess when there are none.
    func addBox(around p: CGPoint) {
        guard let size = current?.size else { return }
        let sides = boxes.filter { !$0.uncertain }.map { max($0.rect.width, $0.rect.height) }.sorted()
        let side = max(24, sides.isEmpty ? min(size.width, size.height) * 0.12 : sides[sides.count / 2])
        let w = min(side, size.width), h = min(side, size.height)
        addBox(CGRect(x: min(max(0, p.x - w / 2), size.width - w), y: min(max(0, p.y - h / 2), size.height - h),
                      width: w, height: h))
    }

    // MARK: checking the uncertain ones

    /// Look at the first uncertain box of the file on screen, then at the
    /// next, and (`all`) at those of the other files.
    func startChecking(all: Bool) {
        checkingAll = all
        nextCheck()
    }

    func stopChecking() { checking = nil }

    private func check(_ box: EditBox) {
        checkingAll = false
        selection = nil
        stopPlaying()
        checking = box.id
    }

    private func nextCheck() {
        selection = nil
        checking = nil
        if let item = current, item.doubts > 0 {
            if let flag = item.videoPlan?.flags.first(where: { $0.track != nil }), let frame = flag.frame {
                seek(to: frame)
                checking = flag.track.map { "t\($0)" }
            } else {
                checking = boxes.first(where: \.uncertain)?.id
            }
            return
        }
        if checkingAll, let next = items.first(where: { $0.status == .review }) {
            currentID = next.id
            nextCheck()
        }
    }

    /// The answer to "Is it a face?".
    func answer(isFace: Bool) {
        guard let box = boxes.first(where: { $0.id == checking }) else { return stopChecking() }
        let all = checkingAll
        if isFace { confirm([box]) } else { removeBox(box) }
        checkingAll = all
        nextCheck()
    }

    /// Keep everything uncertain covered, without looking at each one.
    func keepAllDoubts() {
        let ids = checkingAll ? items.filter { $0.status == .review }.map(\.id) : [currentID].compactMap { $0 }
        for id in ids {
            guard let i = index(of: id) else { continue }
            items[i].undo.append(items[i].edits)
            items[i].edits.confirmed.formUnion(doubtKeys(items[i]))
            rebuild(i)
        }
        checking = nil
        refreshPreview()
    }

    private func confirm(_ list: [EditBox]) {
        guard let item = current else { return }
        var keys: Set<String> = []
        for box in list {
            switch box.owner {
            case let .found(key): keys.insert(key)
            case let .track(id): keys.formUnion(trackKeys(item, id))
            default: break
            }
        }
        edit { $0.edits.confirmed.formUnion(keys) }
    }

    private func trackKeys(_ item: Item, _ id: Int) -> [String] {
        item.videoPlan?.tracks.first { $0.id == id }?.detections.map { Edits.detectionKey($0.key, $0.value) } ?? []
    }

    private func doubtKeys(_ item: Item) -> [String] {
        if let v = item.videoPlan { return Set(v.flags.compactMap(\.track)).flatMap { trackKeys(item, $0) } }
        guard let plan = item.plan else { return [] }
        return Set(plan.flags.compactMap(\.box)).map { Edits.key(plan.boxes[$0]) }
    }

    /// Every covered box (worker.edit_boxes), with who owns it. For a video,
    /// those at a frame, by default the one on screen.
    private func boxes(of item: Item, at frame: Int? = nil) -> [EditBox] {
        func rect(_ b: Box) -> CGRect { CGRect(x: b.x, y: b.y, width: b.w, height: b.h) }
        if let plan = item.videoPlan {
            let frame = frame ?? item.index ?? 0
            let flagged = Set(plan.flags.compactMap(\.track))
            var out: [EditBox] = []
            for t in plan.tracks where t.enabled {
                if let b = Tracking.coverage(t, extend: plan.extendFrames, frameCount: plan.frameCount)[frame] {
                    out.append(EditBox(id: "t\(t.id)", owner: .track(t.id), rect: rect(b),
                                       uncertain: flagged.contains(t.id)))
                }
            }
            for (j, m) in item.edits.manual.enumerated() where m.start <= frame && frame <= m.end {
                out.append(EditBox(id: "m\(j)", owner: .manual(j), rect: rect(m.box), uncertain: false,
                                   start: m.start, end: m.end))
            }
            return out
        }
        guard let plan = item.plan else { return [] }
        let uncertain = Set(plan.flags.compactMap(\.box))
        var drawn = 0
        return plan.boxes.enumerated().map { i, b in
            let owner: EditBox.Owner
            if b.source == .manual {
                owner = .drawn(drawn)
                drawn += 1
            } else {
                owner = .found(key: Edits.key(b))
            }
            return EditBox(id: "b\(i)", owner: owner, rect: rect(b), uncertain: uncertain.contains(i))
        }
    }

    private func edit(_ change: (inout Item) -> Void) {
        guard let id = currentID, let i = index(of: id) else { return }
        notice = nil
        items[i].undo.append(items[i].edits)
        change(&items[i])
        rebuild(i)
        refreshPreview()
    }

    var canUndo: Bool { !(current?.undo.isEmpty ?? true) }

    func undo() {
        guard let id = currentID, let i = index(of: id), let last = items[i].undo.popLast() else { return }
        items[i].edits = last
        selection = nil
        rebuild(i)
        refreshPreview()
    }

    /// A box put by hand: on a photo it covers that area; on a video
    /// it covers it, still, for the whole video (the span can then be narrowed).
    func addBox(_ rect: CGRect) {
        guard let item = current else { return }
        if item.kind == .video {
            let j = item.edits.manual.count
            stopPlaying()
            edit { $0.edits.manual.append(ManualRange(start: 0, end: max(0, $0.frameCount - 1), box: Edits.box(rect))) }
            selection = "m\(j)"
        } else {
            edit { $0.edits.added.append(Edits.box(rect)) }
            selection = "b\((item.plan?.boxes.count ?? 0))"
        }
    }

    /// A box moved or resized. A found photo box becomes one drawn by hand.
    func moveBox(_ box: EditBox, to rect: CGRect) {
        switch box.owner {
        case let .found(key):
            edit {
                $0.edits.removed.insert(key)
                $0.edits.added.append(Edits.box(rect))
            }
            selection = "b\(boxes.count - 1)"   // the drawn one is last
        case let .drawn(j):
            edit { if $0.edits.added.indices.contains(j) { $0.edits.added[j] = Edits.box(rect) } }
        case let .manual(j):
            edit { if $0.edits.manual.indices.contains(j) { $0.edits.manual[j].box = Edits.box(rect) } }
        case .track:
            break
        }
    }

    /// Uncover: a photo box or a manual video box goes away; a track is switched off.
    func removeBox(_ box: EditBox) {
        switch box.owner {
        case let .found(key):
            selection = nil
            edit { $0.edits.removed.insert(key) }
        case let .drawn(j):
            selection = nil
            edit { if $0.edits.added.indices.contains(j) { $0.edits.added.remove(at: j) } }
        case let .manual(j):
            selection = nil
            edit { if $0.edits.manual.indices.contains(j) { $0.edits.manual.remove(at: j) } }
        case let .track(id):
            selection = nil
            toggleTrack(id)
        }
    }

    func toggleTrack(_ id: Int) {
        guard let base = current?.videoPlans[level], let track = base.tracks.first(where: { $0.id == id }) else { return }
        let keys = track.detections.map { Edits.detectionKey($0.key, $0.value) }
        edit { item in
            if keys.contains(where: item.edits.disabled.contains) {
                item.edits.disabled.subtract(keys)
            } else {
                item.edits.disabled.formUnion(keys)
            }
        }
    }

    /// Video: the selected manual box starts (or ends) at the playhead.
    func setRange(_ j: Int, start: Bool) {
        guard let frame = current?.index else { return }
        edit { item in
            guard item.edits.manual.indices.contains(j) else { return }
            var lo = item.edits.manual[j].start, hi = item.edits.manual[j].end
            if start { lo = frame } else { hi = frame }
            item.edits.manual[j].start = min(lo, hi)
            item.edits.manual[j].end = max(lo, hi)
        }
    }

    // MARK: life cycle

    /// Stop the analysis and the export: the analysis goes back to waiting,
    /// the export to ready, with a notice.
    private func stopWork() {
        if let a = analysis {
            a.task.cancel()
            notice = L.interrupted
        }
        if let e = exporting {
            e.cancel.set()
            e.task.cancel()
        }
    }

    /// How the work is going, for the system's view of it while in the
    /// background (BackgroundWork); when there is none left, the end of it.
    private func reportWork() {
        let remaining = items.filter { $0.status == .waiting || $0.status == .analyzing }.count
        if let e = exporting, let i = index(of: e.now) {
            // A photo is written in a moment: no need to ask iOS for time.
            guard items[i].videoURL != nil else { return }
            work(Double(items[i].progress) / 100, L.bgExporting)
        } else if let a = analysis, let i = index(of: a.id) {
            guard items[i].videoURL != nil || batchDone + remaining > 1 else { return }
            let n = batchDone + remaining
            work((Double(batchDone) + Double(items[i].progress) / 100) / Double(max(1, n)),
                 L.bgAnalyzing(batchDone + 1, n))
        } else {
            batchDone = 0
            background.end()
        }
    }

    private func work(_ fraction: Double, _ subtitle: String) {
        if active {
            background.begin(fraction: fraction, subtitle: subtitle)
        } else {
            background.update(fraction: fraction, subtitle: subtitle)
        }
    }

    /// The app left the screen: the work goes on if iOS granted the time
    /// (detection then on the CPU), otherwise it stops and starts again on
    /// return. Decoded pictures are dropped, and the copies nothing needs removed.
    func didEnterBackground() {
        active = false
        peeking = false
        stopPlaying()
        engine.inBackground.set(true)
        if !background.granted { stopWork() }
        Task { await engine.forget() }
        Privacy.clearCopies(keeping: Set(items.compactMap(\.videoURL)).union(pendingExport?.urls ?? []))
        Privacy.scrub(defaults)
    }
}

/// A flag the export checks between frames.
typealias CancelFlag = SharedFlag

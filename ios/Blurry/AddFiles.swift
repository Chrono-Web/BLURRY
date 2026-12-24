import BlurryKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// The two system pickers, wherever files can be added: PHPicker (Blurry never
/// asks for access to the library) and Files.
struct AddFiles: ViewModifier {
    @Environment(Store.self) private var store
    @Binding var photos: Bool
    @Binding var files: Bool
    @State private var picked: [PhotosPickerItem] = []

    func body(content: Content) -> some View {
        content
            .photosPicker(isPresented: $photos, selection: $picked, matching: .any(of: [.images, .videos]),
                          preferredItemEncoding: .current, photoLibrary: .shared())
            .onChange(of: picked) { _, items in
                guard !items.isEmpty else { return }
                picked = []
                Task { await load(items) }
            }
            .fileImporter(isPresented: $files,
                          allowedContentTypes: ImageIn.extensions.compactMap { UTType(filenameExtension: $0) } + Videos.types,
                          allowsMultipleSelection: true) { result in
                guard case let .success(urls) = result else { return }
                Task { await importFiles(urls) }
            }
    }

    /// The files as they are in the library (current encoding: HEIC stays HEIC,
    /// with its metadata, so that Blurry can report what it removes). Videos
    /// are copied into the app's private temporary folder.
    private func load(_ items: [PhotosPickerItem]) async {
        store.loading = true
        defer { store.loading = false }
        var photos: [(name: String?, ext: String, data: Data)] = []
        var videos: [(name: String?, url: URL)] = []
        var unreadable = false
        for item in items {
            if item.supportedContentTypes.contains(where: { $0.conforms(to: .movie) }) {
                if let movie = try? await item.loadTransferable(type: PickedMovie.self),
                   VideoIn.extensions.contains(movie.url.pathExtension.lowercased()) {
                    videos.append((name: nil, url: movie.url))
                } else {
                    unreadable = true
                }
                continue
            }
            guard let data = try? await item.loadTransferable(type: Data.self) else {
                unreadable = true
                continue
            }
            let type = item.supportedContentTypes.first { ImageIn.extensions.contains($0.preferredFilenameExtension ?? "") }
            photos.append((name: nil, ext: type?.preferredFilenameExtension ?? "jpg", data: data))
        }
        add(photos, videos, unreadable)
    }

    /// Files chosen in Files: photos read into memory, videos copied, each
    /// under its security scope.
    private func importFiles(_ urls: [URL]) async {
        store.loading = true
        defer { store.loading = false }
        var videos: [(name: String?, url: URL)] = []
        var photos: [(name: String?, ext: String, data: Data)] = []
        var unreadable = false
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            if VideoIn.extensions.contains(url.pathExtension.lowercased()) {
                if let copy = try? Videos.copy(url) { videos.append((name: url.lastPathComponent, url: copy)) }
                else { unreadable = true }
            } else if let data = try? Data(contentsOf: url) {
                photos.append((name: url.lastPathComponent, ext: url.pathExtension, data: data))
            } else {
                unreadable = true
            }
        }
        add(photos, videos, unreadable)
    }

    private func add(_ photos: [(name: String?, ext: String, data: Data)], _ videos: [(name: String?, url: URL)],
                     _ unreadable: Bool) {
        store.notice = nil
        if !photos.isEmpty { store.add(photos) }
        if !videos.isEmpty { store.addVideos(videos) }
        if unreadable { store.notice = L.unreadable }
    }
}

extension View {
    func addFiles(photos: Binding<Bool>, files: Binding<Bool>) -> some View {
        modifier(AddFiles(photos: photos, files: files))
    }
}

/// A video from the photo library, copied by the system and then into the
/// app's private temporary folder.
struct PickedMovie: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(movie.url)
        } importing: { received in
            PickedMovie(url: try Videos.copy(received.file))
        }
    }
}

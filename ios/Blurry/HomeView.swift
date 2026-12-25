import SwiftUI

/// The first screen: what Blurry is for, and the two ways to choose files.
struct HomeView: View {
    @Environment(Store.self) private var store
    @State private var photos = false
    @State private var files = false
    @State private var showSettings = false
    @State private var showAbout = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Spacer(minLength: 12)
                ZStack {
                    CornerTicks(length: 24)
                        .stroke(accent, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                        .frame(width: 160, height: 160)
                    MascotView()
                        .frame(width: 132, height: 132)
                }
                Text(L.homeTitle)
                    .font(.largeTitle.bold())
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 30)
                Spacer(minLength: 12)
                messages
                VStack(spacing: 12) {
                    Button { photos = true } label: { Wide(L.choosePhotos, systemImage: "photo.on.rectangle") }
                        .primaryAction()
                    Button { files = true } label: { Wide(L.chooseFiles, systemImage: "folder") }
                        .secondaryAction()
                }
                .disabled(store.loading || store.fatal != nil)
                Label(L.offline, systemImage: "lock")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.top, 18)
                Button(L.madeBy) { showAbout = true }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(minHeight: 44)
            }
            .frame(maxWidth: 400)
            .padding(.horizontal, 24)
            .padding(.bottom, 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black.ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel(L.settingsTitle)
                }
            }
        }
        .addFiles(photos: $photos, files: $files)
        .sheet(isPresented: $showSettings) { SettingsView().environment(store).tint(.white) }
        .sheet(isPresented: $showAbout) { AboutSheet().tint(.white) }
    }

    @ViewBuilder
    private var messages: some View {
        Group {
            if let fatal = store.fatal {
                Text(fatal).foregroundStyle(.red)
            } else if store.loading {
                HStack(spacing: 8) {
                    ProgressView()
                    Text(L.copying).foregroundStyle(.secondary)
                }
            } else if let notice = store.notice {
                Text(notice).foregroundStyle(.orange)
            }
        }
        .font(.footnote)
        .multilineTextAlignment(.center)
        .padding(.bottom, 14)
    }
}

import SwiftUI

let chronoURL = URL(string: "https://chronocol.com")!
let sourceURL = URL(string: "https://github.com/Chrono-Web/BLURRY")!

/// Who made Blurry, and why. The links open in Safari: the app itself never
/// goes online.
struct AboutView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                ZStack {
                    CornerTicks(length: 11)
                        .stroke(accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                        .frame(width: 72, height: 72)
                    MascotView(greet: false)
                        .frame(width: 60, height: 60)
                }
                Text(L.aboutHeading)
                    .font(.title.bold())
                    .fixedSize(horizontal: false, vertical: true)
                part(L.aboutWhoTitle, L.aboutWho)
                part(L.aboutWhyTitle, L.aboutWhy)
                part(L.aboutHowTitle, L.aboutHow)
                VStack(spacing: 12) {
                    Link(destination: chronoURL) { Wide(L.visitChrono) }
                        .primaryAction()
                    Link(destination: sourceURL) { Wide(L.readSource) }
                        .secondaryAction()
                    Text(L.linksNote)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Text(L.photoCredit)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: 520, alignment: .leading)
            .padding(24)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle(L.aboutPage)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func part(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.headline)
            Text(text)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The same page opened from the first screen.
struct AboutSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            AboutView()
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button(L.close) { dismiss() } }
                }
        }
        .preferredColorScheme(.dark)
        .pageSized()
    }
}

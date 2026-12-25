import SwiftUI

/// One page before any file is loaded: Blurry covers, you check.
struct WelcomeView: View {
    @Environment(Store.self) private var store

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Text(L.welcomeTitle)
                        .font(.largeTitle.bold())
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 28)
                    // Not taller than this: on iPad the three lines below must show too.
                    BeforeAfter()
                        .frame(maxWidth: .infinity, maxHeight: 340)
                    row("eye", L.welcomeCheckTitle, L.welcomeCheck)
                    row("lock", L.welcomePrivacyTitle, L.welcomePrivacy)
                    row("person.wave.2", L.welcomeLimitsTitle, L.welcomeLimits)
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 16)
            }
            .scrollBounceBehavior(.basedOnSize)
            Button { store.finishOnboarding() } label: { Wide(L.understood) }
                .primaryAction()
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
        }
        .frame(maxWidth: 520)
        .preferredColorScheme(.dark)
        .pageSized()
    }

    private func row(_ symbol: String, _ title: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Image(systemName: symbol).font(.headline).frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The same picture, half as it was and half covered (NASA, public domain).
private struct BeforeAfter: View {
    var body: some View {
        Image("welcome-after")
            .resizable()
            .aspectRatio(contentMode: .fit)
            .overlay {
                GeometryReader { geo in
                    Image("welcome-before")
                        .resizable()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .mask(alignment: .leading) { Rectangle().frame(width: geo.size.width / 2) }
                    Rectangle().fill(.white)
                        .frame(width: 3, height: geo.size.height)
                        .offset(x: geo.size.width / 2 - 1.5)
                }
            }
            .overlay(alignment: .bottomLeading) { tag(L.before) }
            .overlay(alignment: .bottomTrailing) { tag(L.after) }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(L.welcomePicture)
    }

    private func tag(_ text: String) -> some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .padding(.horizontal, 11)
            .padding(.vertical, 5)
            .background(.black.opacity(0.78), in: Capsule())
            .padding(12)
    }
}

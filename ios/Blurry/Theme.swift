import SwiftUI

// One meaning per colour: white for what can be done, green for what is
// covered or done, orange for what deserves a look. Buttons are the system's.
let accent = Color(red: 0x49 / 255, green: 0xDC / 255, blue: 0x18 / 255)

/// Four L-shaped corner marks.
struct CornerTicks: Shape {
    var length: CGFloat = 12

    func path(in r: CGRect) -> Path {
        var p = Path()
        for (x, y, dx, dy) in [(r.minX, r.minY, 1.0, 1.0), (r.maxX, r.minY, -1.0, 1.0),
                               (r.minX, r.maxY, 1.0, -1.0), (r.maxX, r.maxY, -1.0, -1.0)] {
            p.move(to: CGPoint(x: x + dx * length, y: y))
            p.addLine(to: CGPoint(x: x, y: y))
            p.addLine(to: CGPoint(x: x, y: y + dy * length))
        }
        return p
    }
}

extension View {
    /// The one main action of a screen: the system's prominent button, large.
    /// It is white, so the label is black.
    func primaryAction() -> some View {
        buttonStyle(.borderedProminent).controlSize(.large).foregroundStyle(.black)
    }

    /// The action beside it: the system's bordered button, large.
    func secondaryAction() -> some View {
        buttonStyle(.bordered).controlSize(.large)
    }

    /// On iPad, a sheet tall enough for a page of text.
    @ViewBuilder
    func pageSized() -> some View {
        if #available(iOS 18.0, *) { presentationSizing(.page) } else { self }
    }

    /// The tools under the picture: glass where the system has it.
    @ViewBuilder
    func toolStyle() -> some View {
        if #available(iOS 26.0, *) {
            buttonStyle(.glass)
        } else {
            buttonStyle(.bordered).buttonBorderShape(.capsule)
        }
    }
}

/// A label that fills the button's width, for the large actions at the bottom.
struct Wide: View {
    let text: String
    var symbol: String?

    init(_ text: String, systemImage: String? = nil) {
        self.text = text
        symbol = systemImage
    }

    var body: some View {
        Group {
            if let symbol { Label(text, systemImage: symbol) } else { Text(text) }
        }
        .fontWeight(.semibold)
        .frame(maxWidth: .infinity)
    }
}

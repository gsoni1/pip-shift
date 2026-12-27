import SwiftUI
import PiPCore

/// A self-contained example that runs the same placement algorithm as the live player.
struct MovePreview: View {
    let instantSnap: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var replay = 0
    @State private var shifted = false

    private static let bounds = CGRect(x: 0, y: 0, width: 400, height: 162)
    private static let start = CGRect(x: 80, y: 61, width: 140, height: 80)
    private static let textLines = [106, 181, 169, 140, 187, 153, 116].enumerated().map { i, w in
        CGRect(x: 47, y: [50, 69, 78, 87, 104, 113, 122][i], width: w, height: i == 0 ? 8 : 4)
    }
    private static let destination = Placement.bestFrame(
        current: start, visible: bounds, text: textLines, obstacles: [], pointer: nil
    )

    var body: some View {
        let frame = shifted ? Self.destination : Self.start
        ZStack(alignment: .topLeading) {
            backdrop
            article
            landscape
                .frame(width: frame.width, height: frame.height)
                .clipShape(.rect(cornerRadius: 10))
                .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.white.opacity(0.45)) }
                .shadow(color: Color(red: 0.06, green: 0.09, blue: 0.24).opacity(0.32), radius: 7, y: 4)
                .offset(x: frame.minX, y: frame.minY)
            Button { replay += 1 } label: {
                Label("Replay", systemImage: "arrow.counterclockwise")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color(red: 0.07, green: 0.22, blue: 0.29))
                    .padding(.vertical, 5).padding(.horizontal, 10)
                    .background(.white.opacity(0.78), in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Replay example of moving video away from text")
            .help("Preview a move without using your screen")
            .offset(x: 312, y: 12)
        }
        .frame(width: Self.bounds.width, height: Self.bounds.height)
        .clipShape(.rect(cornerRadius: 16))
        .task(id: replay) {
            shifted = false
            do {
                if !reduceMotion || replay > 0 {
                    // Give the viewer a moment to see the starting position, even for a snap.
                    try await Task.sleep(for: .milliseconds(instantSnap ? 350 : 850))
                }
                withAnimation(reduceMotion || instantSnap ? nil : .spring(duration: 0.72, bounce: 0.14)) {
                    shifted = true
                }
            } catch {}
        }
    }

    private var backdrop: some View {
        Canvas { context, size in
            let area = Path(CGRect(origin: .zero, size: size))
            context.fill(area, with: .linearGradient(Gradient(colors: [
                Color(red: 0.80, green: 0.93, blue: 1),
                Color(red: 0.43, green: 0.82, blue: 0.84)
            ]), startPoint: .zero, endPoint: CGPoint(x: 380, y: 170)))
            for i in 0...12 {
                let offset = CGFloat(i) * 8
                var wave = Path()
                wave.move(to: CGPoint(x: 105 + offset, y: 180))
                wave.addCurve(to: CGPoint(x: 375 + offset, y: -20),
                              control1: CGPoint(x: 175 + offset, y: 15),
                              control2: CGPoint(x: 264 + offset, y: 159))
                context.stroke(wave, with: .color(.white.opacity(0.32)), lineWidth: 1)
            }
        }
        .accessibilityHidden(true)
    }

    private var article: some View {
        Canvas { context, _ in
            let browser = Path(roundedRect: CGRect(x: 25, y: 18, width: 262, height: 126), cornerRadius: 10)
            context.drawLayer { layer in
                layer.addFilter(.shadow(color: .black.opacity(0.12), radius: 7, y: 3))
                layer.fill(browser, with: .color(.white))
            }
            context.clip(to: browser)
            context.fill(Path(CGRect(x: 25, y: 18, width: 262, height: 18)),
                         with: .color(Color(red: 0.94, green: 0.96, blue: 0.97)))
            for (i, color) in [Color.red, .orange, .green].enumerated() {
                context.fill(Path(ellipseIn: CGRect(x: 34 + i * 8, y: 25, width: 4, height: 4)),
                             with: .color(color.opacity(0.74)))
            }
            context.fill(Path(roundedRect: CGRect(x: 88, y: 23, width: 136, height: 8), cornerRadius: 3),
                         with: .color(.white))
            let ink = Color(red: 0.12, green: 0.22, blue: 0.34)
            for (i, line) in Self.textLines.enumerated() {
                context.fill(Path(roundedRect: line, cornerRadius: 2),
                             with: .color(ink.opacity(i == 0 ? 0.86 : 0.22)))
            }
        }
        .accessibilityHidden(true)
    }

    private var landscape: some View {
        ZStack {
            Canvas { context, size in
                let sky = Gradient(colors: [
                    Color(red: 0.46, green: 0.40, blue: 0.88), Color(red: 0.99, green: 0.56, blue: 0.52),
                    Color(red: 1, green: 0.82, blue: 0.48)
                ])
                context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                    sky, startPoint: .zero, endPoint: CGPoint(x: 10, y: 58)))
                context.fill(Path(ellipseIn: CGRect(x: 94, y: 16, width: 24, height: 24)),
                             with: .color(Color(red: 1, green: 0.92, blue: 0.64)))
                func ridge(_ coordinates: [(Int, Int)], _ color: Color) {
                    var path = Path()
                    path.move(to: CGPoint(x: 0, y: 80))
                    for (x, y) in coordinates { path.addLine(to: CGPoint(x: x, y: y)) }
                    path.addLine(to: CGPoint(x: 140, y: 80))
                    path.closeSubpath()
                    context.fill(path, with: .color(color))
                }
                ridge([(0, 27), (24, 33), (42, 22), (72, 46), (99, 32), (109, 35), (140, 25)],
                      Color(red: 0.49, green: 0.34, blue: 0.66))
                ridge([(0, 30), (18, 23), (44, 43), (58, 40), (92, 57), (123, 39), (140, 35)],
                      Color(red: 0.24, green: 0.23, blue: 0.52))
                ridge([(0, 42), (15, 49), (32, 46), (60, 59), (73, 62), (111, 55), (140, 40)],
                      Color(red: 0.085, green: 0.11, blue: 0.27))
                for (w, opacity) in [(120, 0.32), (48, 0.96)] {
                    context.fill(Path(roundedRect: CGRect(x: 10, y: 70, width: w, height: 2), cornerRadius: 1),
                                 with: .color(.white.opacity(opacity)))
                }
            }
            Image(systemName: "play.fill")
                .font(.system(size: 13))
                .foregroundStyle(.white)
                .padding(.leading, 2)
                .frame(width: 30, height: 30)
                .background(.black.opacity(0.32), in: Circle())
        }
        .accessibilityHidden(true)
    }
}

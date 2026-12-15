import SwiftUI
import CordeKit

struct LineView: View {
    @ObservedObject var line: Line
    @ObservedObject var state: LineState
    weak var actions: ItemActions?

    private var shown: [Item] {
        state.query.isEmpty ? line.hanging : line.matching(state.query)
    }

    var body: some View {
        GeometryReader { geo in
            let metrics = state.metrics
            let style = state.theme.style
            let items = shown
            let rope = Rope(width: geo.size.width, spacing: metrics.spacing)
            let xs = rope.positions(count: items.count)
            ZStack(alignment: .topLeading) {
                RopeView(rope: rope, style: style)
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    HangingView(item: item, state: state, actions: actions)
                        .frame(width: metrics.cardWidth + 24, height: geo.size.height, alignment: .top)
                        .position(x: xs[index], y: rope.y(at: xs[index]) - 9 + geo.size.height / 2)
                        .transition(.asymmetric(insertion: .move(edge: .top).combined(with: .opacity),
                                                removal: .opacity.combined(with: .scale(scale: 0.8, anchor: .top))))
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .offset(y: state.revealed ? 0 : -geo.size.height)
            .opacity(state.revealed ? 1 : 0)
            .animation(.spring(response: 0.42, dampingFraction: 0.82), value: state.revealed)
            .animation(.spring(response: 0.4, dampingFraction: 0.8), value: items.map(\.id))
        }
    }
}

struct RopeShape: Shape {
    let rope: Rope

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: rope.top))
        path.addQuadCurve(to: CGPoint(x: rope.width, y: rope.top), control: rope.control)
        return path
    }
}

struct RopeView: View {
    let rope: Rope
    let style: ThemeStyle

    var body: some View {
        ZStack(alignment: .topLeading) {
            RopeShape(rope: rope)
                .stroke(style.rope, style: StrokeStyle(lineWidth: style.ropeWidth, lineCap: .round))
                .shadow(color: .black.opacity(0.25), radius: 1.5, y: 1)
            if style.braided {
                RopeShape(rope: rope)
                    .stroke(style.accent.opacity(0.75),
                            style: StrokeStyle(lineWidth: style.ropeWidth * 0.6, lineCap: .round, dash: [5, 6]))
            }
            if let charm = style.charm {
                let step: CGFloat = 90
                let count = Int(rope.width / step)
                ForEach(0..<max(count, 0), id: \.self) { n in
                    let x = step / 2 + CGFloat(n) * step
                    Image(systemName: charm)
                        .font(.system(size: n % 2 == 0 ? 7 : 5))
                        .foregroundStyle(style.accent.opacity(0.85))
                        .position(x: x, y: rope.y(at: x) + 6)
                }
            }
        }
    }
}

struct HangingView: View {
    let item: Item
    @ObservedObject var state: LineState
    weak var actions: ItemActions?

    @State private var angle: Double = 0
    @State private var image: NSImage?

    private var hovered: Bool { state.hovered == item.id }
    private var copied: Bool { state.copied == item.id }
    private var selected: Bool { state.selected.contains(item.id) }

    var body: some View {
        let style = state.theme.style
        VStack(spacing: -7) {
            Peg(pinned: item.pinned, style: style)
                .zIndex(1)
            CardView(item: item, metrics: state.metrics, style: style, image: image)
                .overlay {
                    if selected {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(style.accent, lineWidth: 3)
                    }
                }
                .overlay(alignment: .topLeading) {
                    if hovered && state.selected.isEmpty {
                        CloseBadge()
                            .offset(x: -6, y: -6)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .overlay {
                    if copied {
                        CopiedBadge()
                            .transition(.scale(scale: 0.6).combined(with: .opacity))
                    }
                }
                .overlay(
                    ItemControlView(item: item, actions: actions, onHover: { inside in
                        if inside {
                            state.hovered = item.id
                        } else if state.hovered == item.id {
                            state.hovered = nil
                        }
                    })
                )
                .scaleEffect(hovered ? 1.04 : 1, anchor: .top)
                .animation(.spring(response: 0.25, dampingFraction: 0.7), value: hovered)
                .animation(.spring(response: 0.3, dampingFraction: 0.6), value: copied)
                .animation(.easeOut(duration: 0.15), value: selected)
        }
        .rotationEffect(.degrees(angle), anchor: .top)
        .onAppear {
            loadImage()
            swing(Double.random(in: 5...9))
        }
        .onChange(of: item.revision) { _, _ in
            loadImage()
            swing(4)
        }
        .onChange(of: state.swing) { _, _ in swing(Double.random(in: 3...6)) }
        .onChange(of: state.revealed) { _, revealed in if revealed { swing(Double.random(in: 4...7)) } }
        .onChange(of: copied) { _, now in if now { swing(2.5) } }
    }

    private func loadImage() {
        guard item.isFile, let file = item.file else { return }
        Thumbnails.load(file, video: item.kind == .video) { image = $0 }
    }

    private func swing(_ amount: Double) {
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) { angle = Bool.random() ? amount : -amount }
        DispatchQueue.main.async {
            withAnimation(.interpolatingSpring(stiffness: 38, damping: 2.4)) { angle = 0 }
        }
    }
}

struct CloseBadge: View {
    var body: some View {
        Image(systemName: "xmark")
            .font(.system(size: 8.5, weight: .bold))
            .foregroundStyle(.primary)
            .frame(width: 18, height: 18)
            .background(.regularMaterial, in: Circle())
            .overlay(Circle().strokeBorder(.black.opacity(0.15), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
    }
}

struct CopiedBadge: View {
    var body: some View {
        Label(tr("Copié"), systemImage: "checkmark")
            .font(.system(size: 11, weight: .semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.regularMaterial, in: Capsule())
            .shadow(color: .black.opacity(0.2), radius: 3, y: 1)
    }
}

extension Color {
    static let rope = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            ? NSColor(red: 0.85, green: 0.80, blue: 0.72, alpha: 1)
            : NSColor(red: 0.45, green: 0.38, blue: 0.30, alpha: 1)
    })
}

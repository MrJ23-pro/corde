import SwiftUI

enum Theme: String, CaseIterable {
    case classic, girly, kawaii, pastel, night

    var title: String {
        switch self {
        case .classic: tr("Classique")
        case .girly: tr("Girly")
        case .kawaii: tr("Kawaii")
        case .pastel: tr("Pastel")
        case .night: tr("Nuit")
        }
    }

    var style: ThemeStyle {
        switch self {
        case .classic:
            ThemeStyle(rope: .rope, ropeWidth: 1.6, braided: false, peg: .wood,
                       pegColors: [Color(red: 0.86, green: 0.71, blue: 0.52), Color(red: 0.70, green: 0.53, blue: 0.35)],
                       frame: nil, border: .white.opacity(0.4), borderWidth: 0.6,
                       paper: Color(nsColor: .textBackgroundColor), ink: Color(nsColor: .textColor),
                       shadow: .black.opacity(0.28), accent: .accentColor, charm: nil)
        case .girly:
            ThemeStyle(rope: Color(red: 0.96, green: 0.45, blue: 0.66), ropeWidth: 2, braided: false, peg: .heart,
                       pegColors: [Color(red: 1, green: 0.55, blue: 0.75), Color(red: 0.93, green: 0.29, blue: 0.56)],
                       frame: Color(red: 1, green: 0.86, blue: 0.92), border: Color(red: 1, green: 0.6, blue: 0.78),
                       borderWidth: 1.5,
                       paper: Color(red: 1, green: 0.95, blue: 0.97), ink: Color(red: 0.45, green: 0.12, blue: 0.3),
                       shadow: Color(red: 0.9, green: 0.3, blue: 0.55).opacity(0.35),
                       accent: Color(red: 0.95, green: 0.3, blue: 0.6), charm: "heart.fill")
        case .kawaii:
            ThemeStyle(rope: .white, ropeWidth: 2.4, braided: true, peg: .bow,
                       pegColors: [Color(red: 1, green: 0.25, blue: 0.35), Color(red: 0.85, green: 0.07, blue: 0.2)],
                       frame: .white, border: Color(red: 1, green: 0.72, blue: 0.8), borderWidth: 2.5,
                       paper: Color(red: 1, green: 0.97, blue: 0.98), ink: Color(red: 0.35, green: 0.15, blue: 0.22),
                       shadow: Color(red: 1, green: 0.45, blue: 0.6).opacity(0.4),
                       accent: Color(red: 1, green: 0.25, blue: 0.4), charm: "heart.fill")
        case .pastel:
            ThemeStyle(rope: Color(red: 0.7, green: 0.62, blue: 0.9), ropeWidth: 1.8, braided: false, peg: .round,
                       pegColors: [Color(red: 0.7, green: 0.92, blue: 0.85), Color(red: 0.55, green: 0.82, blue: 0.78)],
                       frame: Color(red: 0.94, green: 0.92, blue: 1), border: Color(red: 0.82, green: 0.78, blue: 0.98),
                       borderWidth: 1.5,
                       paper: Color(red: 0.98, green: 0.98, blue: 1), ink: Color(red: 0.25, green: 0.22, blue: 0.4),
                       shadow: Color(red: 0.5, green: 0.4, blue: 0.8).opacity(0.25),
                       accent: Color(red: 0.55, green: 0.45, blue: 0.9), charm: "sparkle")
        case .night:
            ThemeStyle(rope: Color(red: 0.95, green: 0.82, blue: 0.45), ropeWidth: 1.4, braided: false, peg: .star,
                       pegColors: [Color(red: 1, green: 0.88, blue: 0.5), Color(red: 0.9, green: 0.68, blue: 0.2)],
                       frame: Color(red: 0.1, green: 0.12, blue: 0.24), border: Color(red: 0.3, green: 0.34, blue: 0.6),
                       borderWidth: 1,
                       paper: Color(red: 0.13, green: 0.15, blue: 0.28), ink: Color(red: 0.92, green: 0.92, blue: 1),
                       shadow: .black.opacity(0.5),
                       accent: Color(red: 1, green: 0.82, blue: 0.4), charm: "star.fill")
        }
    }
}

struct ThemeStyle {
    enum PegShape { case wood, heart, bow, round, star }

    let rope: Color
    let ropeWidth: CGFloat
    let braided: Bool
    let peg: PegShape
    let pegColors: [Color]
    let frame: Color?
    let border: Color
    let borderWidth: CGFloat
    let paper: Color
    let ink: Color
    let shadow: Color
    let accent: Color
    let charm: String?
}

struct Peg: View {
    let pinned: Bool
    let style: ThemeStyle

    private var fill: LinearGradient {
        let colors = pinned ? [Color(white: 0.5), Color(white: 0.3)] : style.pegColors
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    var body: some View {
        Group {
            switch style.peg {
            case .wood:
                ZStack {
                    RoundedRectangle(cornerRadius: 2.5, style: .continuous).fill(fill).frame(width: 8, height: 24)
                    Rectangle().fill(.black.opacity(0.25)).frame(width: 0.8, height: 20)
                    Circle().fill(Color(white: 0.85)).frame(width: 3.5, height: 3.5).offset(y: -3)
                }
            case .heart:
                ZStack {
                    RoundedRectangle(cornerRadius: 2, style: .continuous).fill(fill).frame(width: 6, height: 20)
                    Image(systemName: "heart.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(fill)
                        .offset(y: 3)
                }
            case .bow:
                ZStack {
                    RoundedRectangle(cornerRadius: 2, style: .continuous).fill(fill).frame(width: 5, height: 18)
                    Bow().fill(fill).frame(width: 26, height: 14).offset(y: 2)
                    Circle().fill(style.pegColors.last ?? .red).frame(width: 6, height: 6).offset(y: 2)
                }
            case .round:
                ZStack {
                    Capsule().fill(fill).frame(width: 8, height: 22)
                    Circle().fill(.white.opacity(0.8)).frame(width: 4, height: 4).offset(y: -4)
                }
            case .star:
                ZStack {
                    RoundedRectangle(cornerRadius: 1.5).fill(fill).frame(width: 4, height: 18)
                    Image(systemName: "star.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(fill)
                        .offset(y: 3)
                }
            }
        }
        .frame(width: 28, height: 26)
        .shadow(color: .black.opacity(0.3), radius: 1.2, y: 1)
    }
}

struct Bow: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let mid = CGPoint(x: rect.midX, y: rect.midY)
        path.move(to: mid)
        path.addCurve(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.1),
                      control1: CGPoint(x: rect.midX - rect.width * 0.15, y: rect.minY - rect.height * 0.2),
                      control2: CGPoint(x: rect.minX + rect.width * 0.1, y: rect.minY - rect.height * 0.1))
        path.addCurve(to: mid,
                      control1: CGPoint(x: rect.minX - rect.width * 0.05, y: rect.maxY),
                      control2: CGPoint(x: rect.midX - rect.width * 0.15, y: rect.maxY + rect.height * 0.15))
        path.addCurve(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.1),
                      control1: CGPoint(x: rect.midX + rect.width * 0.15, y: rect.minY - rect.height * 0.2),
                      control2: CGPoint(x: rect.maxX - rect.width * 0.1, y: rect.minY - rect.height * 0.1))
        path.addCurve(to: mid,
                      control1: CGPoint(x: rect.maxX + rect.width * 0.05, y: rect.maxY),
                      control2: CGPoint(x: rect.midX + rect.width * 0.15, y: rect.maxY + rect.height * 0.15))
        return path
    }
}

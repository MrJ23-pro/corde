import SwiftUI
import CordeKit

struct CardView: View {
    let item: Item
    let metrics: Metrics
    let style: ThemeStyle
    let image: NSImage?

    var body: some View {
        content
            .padding(4)
            .background {
                let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
                if let frame = style.frame {
                    shape.fill(frame.opacity(0.92))
                } else {
                    shape.fill(.ultraThinMaterial)
                }
            }
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(style.border, lineWidth: style.borderWidth))
            .shadow(color: style.shadow, radius: 7, y: 4)
    }

    @ViewBuilder private var content: some View {
        switch item.kind {
        case .image, .video:
            photo
        case .text:
            NoteView(text: item.text ?? "", date: item.added, metrics: metrics, style: style)
        case .link:
            LinkView(url: item.linkURL, metrics: metrics, style: style)
        }
    }

    private var photoSize: CGSize {
        let maxW = metrics.cardWidth - 8, maxH = metrics.photoMaxHeight
        guard let size = image?.size, size.width > 0, size.height > 0 else {
            return CGSize(width: maxW, height: maxH * 0.65)
        }
        let scale = min(maxW / size.width, maxH / size.height)
        return CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
    }

    private var photo: some View {
        ZStack {
            if let image {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fill)
            } else {
                Rectangle().fill(.quaternary)
            }
            if item.kind == .video {
                Image(systemName: "play.fill")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(.black.opacity(0.45), in: Circle())
            }
        }
        .frame(width: photoSize.width, height: photoSize.height)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

struct NoteView: View {
    let text: String
    let date: Date
    let metrics: Metrics
    let style: ThemeStyle

    private var lines: [Substring] {
        text.split(separator: "\n", omittingEmptySubsequences: false)
    }

    private var title: String {
        let first = lines.first { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? ""
        return first.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: #"^#+\s*"#, with: "", options: .regularExpression)
    }

    private var rest: String {
        guard let index = lines.firstIndex(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) else { return "" }
        return lines[(index + 1)...].joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var looksLikeCode: Bool {
        if text.contains("```") { return true }
        let codeLines = lines.filter { line in
            line.hasPrefix("    ") || line.hasPrefix("\t") || line.hasSuffix(";") || line.hasSuffix("{") || line.hasSuffix("}")
        }
        return lines.count > 1 && codeLines.count * 2 >= lines.count
    }

    private var styledBody: AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: rest, options: options)) ?? AttributedString(rest)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if looksLikeCode {
                Text(text.replacingOccurrences(of: "```", with: "").trimmingCharacters(in: .newlines))
                    .font(.system(size: 9, design: .monospaced))
                    .lineLimit(8)
            } else {
                Text(title)
                    .font(.system(size: 11.5, weight: .bold))
                    .lineLimit(2)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(date, format: .dateTime.hour().minute())
                        .foregroundStyle(style.ink.opacity(0.55))
                    if !rest.isEmpty {
                        Text(styledBody)
                            .foregroundStyle(style.ink.opacity(0.85))
                    }
                }
                .font(.system(size: 9.5))
                .lineLimit(5)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(style.ink)
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .frame(width: metrics.cardWidth - 8, height: metrics.photoMaxHeight * 0.92, alignment: .topLeading)
        .background(style.paper, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

struct LinkView: View {
    let url: URL?
    let metrics: Metrics
    let style: ThemeStyle

    private var host: String {
        guard let host = url?.host else { return url?.absoluteString ?? "" }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    private var path: String {
        guard let url else { return "" }
        let rest = url.path + (url.query.map { "?" + $0 } ?? "")
        return rest == "/" ? "" : rest
    }

    var body: some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: "link")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(LinearGradient(colors: [style.accent.opacity(0.8), style.accent], startPoint: .top, endPoint: .bottom),
                            in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(host)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(style.ink)
                    .lineLimit(1)
                if !path.isEmpty {
                    Text(path)
                        .font(.system(size: 9.5))
                        .foregroundStyle(style.ink.opacity(0.6))
                        .lineLimit(3)
                        .truncationMode(.middle)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .frame(width: metrics.cardWidth - 8, alignment: .topLeading)
        .background(style.paper, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}

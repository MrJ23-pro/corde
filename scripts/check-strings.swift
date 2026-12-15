import Foundation

let root = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? ".")
let sources = root.appendingPathComponent("Sources/Corde")
let resources = sources.appendingPathComponent("Resources")
let pattern = try NSRegularExpression(pattern: #"tr\("((?:[^"\\]|\\.)*)""#)

var keys = Set<String>()
let files = FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil)?
    .compactMap { $0 as? URL }
    .filter { $0.pathExtension == "swift" } ?? []
for file in files {
    let text = try String(contentsOf: file, encoding: .utf8)
    for match in pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
        guard let range = Range(match.range(at: 1), in: text) else { continue }
        keys.insert(String(text[range]).replacingOccurrences(of: "\\n", with: "\n").replacingOccurrences(of: "\\\"", with: "\""))
    }
}

var missing = 0
let languages = try FileManager.default.contentsOfDirectory(atPath: resources.path).filter { $0.hasSuffix(".lproj") }.sorted()
for language in languages {
    let url = resources.appendingPathComponent(language).appendingPathComponent("Localizable.strings")
    let table = NSDictionary(contentsOf: url) as? [String: String] ?? [:]
    for key in keys.sorted() where table[key] == nil {
        print("\(language) : manque « \(key) »")
        missing += 1
    }
    for key in table.keys.sorted() where !keys.contains(key) {
        print("\(language) : inutilisée « \(key) »")
    }
}
print(missing == 0 ? "OK : \(keys.count) phrases dans \(languages.count) langues" : "\(missing) traduction(s) manquante(s)")
exit(missing == 0 ? 0 : 1)

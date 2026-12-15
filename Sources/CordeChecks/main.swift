import Foundation
import CordeKit

var failures = 0
var passed = 0

func check(_ condition: @autoclosure () -> Bool, _ label: String, line: Int = #line) {
    if condition() {
        passed += 1
    } else {
        failures += 1
        print("ÉCHEC ligne \(line) : \(label)")
    }
}

let work = FileManager.default.temporaryDirectory.appendingPathComponent("corde-checks-\(UUID().uuidString)")
try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: work) }

func makeFile(_ name: String) -> URL {
    let url = work.appendingPathComponent(name)
    FileManager.default.createFile(atPath: url.path, contents: Data([1, 2, 3]))
    return url
}

MainActor.assumeIsolated {
    var discarded: [URL] = []
    let save = work.appendingPathComponent("line.json")
    let line = Line(saveURL: save, limit: 3) { discarded.append($0) }

    let a = makeFile("a.png"), b = makeFile("b.png"), c = makeFile("c.png"), d = makeFile("d.png")
    line.add(.image(a, owned: true))
    line.add(.image(b, owned: false))
    check(line.add(.image(a, owned: true)) == nil, "un même fichier ne s'accroche qu'une fois")
    line.add(.image(c, owned: true))
    line.add(.image(d, owned: true))
    check(line.items.count == 3, "la limite est respectée")
    check(line.items.first?.file == b, "le plus ancien part en premier")
    check(discarded == [a], "un fichier à nous part à la corbeille quand il quitte la corde")

    let bID = line.items[0].id
    line.togglePin(bID)
    line.add(.note("Bonjour\nle monde"))
    check(line.items.contains { $0.id == bID }, "une photo épinglée n'est jamais poussée")
    check(line.hanging.first?.id == bID, "les épinglées passent devant")
    check(line.items.filter { !$0.pinned }.count == 3, "la limite ne compte pas les épinglées")

    line.add(.note("Bonjour\nle monde"))
    check(line.items.filter { $0.kind == .text }.count == 1, "un même texte ne s'accroche pas deux fois")

    line.remove(bID)
    check(!discarded.contains(b), "un fichier qui n'est pas à nous n'est jamais jeté")

    let note = line.items.first { $0.kind == .text }!
    line.setRecognized(note.id, text: "Éléphant")
    check(line.matching("elephant").count == 1, "la recherche ignore accents et casse")
    check(line.matching("monde bonjour").count == 1, "la recherche accepte plusieurs mots")
    check(line.matching("girafe").isEmpty, "la recherche filtre")

    let reloaded = Line(saveURL: save, limit: 3) { _ in }
    check(reloaded.items == line.items, "la corde se recharge à l'identique")

    try? FileManager.default.removeItem(at: d)
    let pruned = Line(saveURL: save, limit: 3) { _ in }
    check(!pruned.items.contains { $0.file == d }, "un fichier disparu quitte la corde au lancement")

    let order = line.items.map(\.id)
    let middle = line.items[1]
    let removed = line.remove(middle.id, keepFile: true)
    check(removed?.id == middle.id, "décrocher rend l'élément")
    line.restore(middle)
    check(line.items.map(\.id) == order, "annuler le remet à sa place")
    line.restore(middle)
    check(line.items.count == order.count, "on ne remet pas deux fois le même")

    line.setPinned(middle.id, true)
    check(line.item(middle.id)?.pinned == true, "épingler")
    line.setPinned(middle.id, false)
    check(line.item(middle.id)?.pinned == false, "détacher")

    let before = line.item(middle.id)!.revision
    line.touch(middle.id)
    check(line.item(middle.id)!.revision == before + 1, "une image modifiée se redessine")

    line.clear()
    check(line.items.isEmpty, "tout décrocher vide la corde")
}

do {
    let stack = UndoStack(limit: 2)
    var log: [String] = []
    stack.push("a") { log.append("a") }
    stack.push("b") { log.append("b") }
    stack.push("c") { log.append("c") }
    check(stack.nextName == "c", "la dernière action s'annule en premier")
    check(stack.undo() == "c" && stack.undo() == "b", "annulations dans l'ordre")
    check(stack.undo() == nil && stack.isEmpty, "la pile garde un nombre limité d'actions")
    check(log == ["c", "b"], "chaque annulation s'exécute")
}

do {
    let suite = "corde.shortcuts.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    check(Shortcut.load("k", default: .toggleLine, from: defaults) == .toggleLine, "raccourci par défaut")
    let custom = Shortcut(keyCode: 0x2D, modifiers: Shortcut.command | Shortcut.shift)
    custom.save("k", to: defaults)
    check(Shortcut.load("k", default: .toggleLine, from: defaults) == custom, "raccourci enregistré")
    check(custom.modifierSymbols == "⇧⌘", "symboles dans l'ordre de macOS")
    check(Shortcut.toggleLine.modifierSymbols == "⌃⌥", "⌃⌥ par défaut")
    check(!Shortcut(keyCode: 0x11, modifiers: Shortcut.shift).isUsable, "Maj seul ne suffit pas")
}

check(Clip.classify("  https://exemple.fr/a/b?c=1 ") == .link(URL(string: "https://exemple.fr/a/b?c=1")!), "un lien est reconnu")
check(Clip.classify("voir https://exemple.fr") == .text("voir https://exemple.fr"), "du texte avec un lien reste du texte")
check(Clip.classify("ftp://exemple.fr") == .text("ftp://exemple.fr"), "seuls http et https font un lien")
check(Clip.classify("   \n ") == nil, "un texte vide est ignoré")
check(MediaType.kind(of: URL(fileURLWithPath: "/x/Capture.PNG")) == .image, "extension en majuscules")
check(MediaType.kind(of: URL(fileURLWithPath: "/x/Enregistrement.mov")) == .video, "les vidéos sont reconnues")
check(MediaType.kind(of: URL(fileURLWithPath: "/x/notes.txt")) == nil, "le reste est ignoré")

do {
    let suite = "corde.checks.\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }

    var system: [String: Any] = ["location": "~/Desktop/Captures", "show-thumbnail": true]
    let folder = work.appendingPathComponent("Captures Corde")
    let settings = CaptureSettings(defaultFolder: folder, defaults: defaults,
                                   read: { system[$0] },
                                   write: { key, value in system[key] = value })

    check(settings.systemLocation.path.hasSuffix("/Desktop/Captures"), "le dossier système est lu, tilde compris")
    try settings.enable()
    check(system["location"] as? String == folder.path, "les captures vont dans notre dossier")
    check(system["show-thumbnail"] as? Bool == false, "la vignette flottante est coupée")
    check(system["target"] as? String == "file", "les captures sont enregistrées en fichier")
    check(FileManager.default.fileExists(atPath: folder.path), "le dossier est créé")
    check(settings.isEnabled, "le mode est actif")

    try settings.enable()
    settings.restore()
    check(system["location"] as? String == "~/Desktop/Captures", "l'emplacement d'origine revient")
    check(system["show-thumbnail"] as? Bool == true, "la vignette d'origine revient")
    check(system["target"] == nil, "un réglage absent redevient absent")
    check(settings.isEnabled, "quitter garde le mode pour le prochain lancement")

    try settings.enable()
    settings.disable()
    check(system["location"] as? String == "~/Desktop/Captures", "désactiver remet tout en place")
    check(!settings.isEnabled, "le mode est coupé")
    check(!settings.hasBackup, "la sauvegarde est effacée")

    let elsewhere = work.appendingPathComponent("Ailleurs")
    try settings.enable()
    try settings.choose(folder: elsewhere)
    check(system["location"] as? String == elsewhere.path, "un autre dossier peut être choisi")
    settings.disable()
    check(system["location"] as? String == "~/Desktop/Captures", "changer de dossier ne perd pas l'origine")
    check(settings.owns(folder.appendingPathComponent("x.png")), "nos captures sont à nous")
    check(!settings.owns(elsewhere.appendingPathComponent("x.png")), "un dossier choisi n'est pas à nous")
} catch {
    failures += 1
    print("ÉCHEC : \(error)")
}

let rope = Rope(width: 1000, spacing: 174)
check(abs(rope.y(at: 0) - 10) < 0.001 && abs(rope.y(at: 1000) - 10) < 0.001, "la corde part des deux bords")
check(abs(rope.y(at: 500) - (10 + rope.sag)) < 0.001, "elle pend au milieu")
let three = rope.positions(count: 3)
check(three == [326, 500, 674], "trois photos centrées et espacées")
let many = rope.positions(count: 30)
check(many.first! >= 40 && many.last! <= 960, "une corde pleine reste dans l'écran")
check(rope.positions(count: 1) == [500], "une seule photo au centre")

print(failures == 0 ? "OK : \(passed) vérifications" : "\(failures) échec(s), \(passed) réussite(s)")
exit(failures == 0 ? 0 : 1)

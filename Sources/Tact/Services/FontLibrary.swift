import AppKit
import CoreText

struct ImportedFont: Identifiable, Hashable {
    let fileName: String
    let family: String
    var id: String { fileName }
}

/// Installed font families plus fonts imported into Tact
/// (copied to ~/Library/Application Support/Tact/Fonts and registered for this app only).
@MainActor
final class FontLibrary: ObservableObject {
    static let shared = FontLibrary()

    @Published private(set) var families: [String] = []
    @Published private(set) var imported: [ImportedFont] = []

    let directory: URL

    private init() {
        directory = TactModel.shared.supportDirectory.appendingPathComponent("Fonts", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        reloadFamilies()
    }

    func reloadFamilies() {
        families = NSFontManager.shared.availableFontFamilies
            .filter { !$0.hasPrefix(".") }
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    func registerImportedFonts(fileNames: [String]) {
        var result: [ImportedFont] = []
        // Only files in this folder, whatever the settings file says.
        for name in fileNames where name == (name as NSString).lastPathComponent && name != ".." {
            let url = directory.appendingPathComponent(name)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            _ = CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            if let family = Self.familyName(of: url) {
                result.append(ImportedFont(fileName: name, family: family))
            }
        }
        imported = result
        reloadFamilies()
    }

    func importFont(from source: URL) throws -> ImportedFont {
        var target = directory.appendingPathComponent(source.lastPathComponent)
        if FileManager.default.fileExists(atPath: target.path) {
            let prefix = String(UUID().uuidString.prefix(6))
            target = directory.appendingPathComponent(prefix + "-" + source.lastPathComponent)
        }
        try FileManager.default.copyItem(at: source, to: target)
        guard let family = Self.familyName(of: target) else {
            try? FileManager.default.removeItem(at: target)
            throw CocoaError(.fileReadCorruptFile)
        }
        _ = CTFontManagerRegisterFontsForURL(target as CFURL, .process, nil)
        let font = ImportedFont(fileName: target.lastPathComponent, family: family)
        imported.append(font)
        reloadFamilies()
        return font
    }

    func remove(_ font: ImportedFont) {
        let url = directory.appendingPathComponent(font.fileName)
        _ = CTFontManagerUnregisterFontsForURL(url as CFURL, .process, nil)
        try? FileManager.default.removeItem(at: url)
        imported.removeAll { $0 == font }
        reloadFamilies()
    }

    static func familyName(of url: URL) -> String? {
        guard let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
              let first = descriptors.first else { return nil }
        return CTFontDescriptorCopyAttribute(first, kCTFontFamilyNameAttribute) as? String
    }
}

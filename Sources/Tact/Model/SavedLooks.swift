import SwiftUI

/// A look you made yourself, kept under a name: every style setting, so it
/// comes back exactly as it was, wherever you use it.
struct SavedLook: Codable, Equatable, Identifiable {
    var id = UUID()
    var name: String
    var style: StyleOverrides
    /// Where it was made: the Dock, the desktop, the menu bar, or nil for
    /// everything. The menu bar menu puts it back there.
    var origin: Surface?
}

extension StyleOverrides {
    /// Every setting of a finished look, so nothing is left to inherit.
    init(_ style: ResolvedStyle) {
        self.init()
        material = style.material
        glassVariant = style.glassVariant
        vibrancy = style.vibrancy
        solidColor = style.solidColor
        gradientStart = style.gradientStart
        gradientEnd = style.gradientEnd
        gradientAngle = style.gradientAngle
        tintMode = style.tintMode
        tintColor = style.tintColor
        tintStrength = style.tintStrength
        roundness = style.roundness
        borderOpacity = style.borderOpacity
        shadow = style.shadow
        typeface = style.typeface
        textScale = style.textScale
        boldTitles = style.boldTitles
        tone = style.tone
        spotColor = style.spotColor
        grain = style.grain
        iconStyle = style.iconStyle
        itemLayout = style.itemLayout
        ringShape = style.ringShape
        indicator = style.indicator
    }
}

extension TactModel {
    var savedLooks: [SavedLook] { config.savedLooks }

    /// The place a scope's look is shown, for the menu bar menu.
    private func origin(of scope: StyleScope) -> Surface? {
        switch scope {
        case .global: return nil
        case .segment(let surface): return surface
        case .widget(let id): return widget(id: id)?.surface
        }
    }

    /// Whether a scope looks exactly like a saved look right now.
    func scope(_ scope: StyleScope, matches look: SavedLook) -> Bool {
        if scope == .global, hasOwnStyles { return false }
        return look.style.applied(to: inheritedStyle(for: scope)) == resolvedStyle(for: scope)
    }

    /// Keeps the look of a scope as it is now, under a name.
    func saveLook(named name: String, from scope: StyleScope) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        let look = SavedLook(
            name: trimmed.isEmpty ? "Look \(config.savedLooks.count + 1)" : trimmed,
            style: StyleOverrides(resolvedStyle(for: scope)),
            origin: origin(of: scope)
        )
        config.savedLooks.append(look)
    }

    /// Puts the look of a scope as it is now into a saved look.
    func updateLook(_ id: UUID, from scope: StyleScope) {
        guard let index = config.savedLooks.firstIndex(where: { $0.id == id }) else { return }
        config.savedLooks[index].style = StyleOverrides(resolvedStyle(for: scope))
        config.savedLooks[index].origin = origin(of: scope)
    }

    func renameLook(_ id: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, let index = config.savedLooks.firstIndex(where: { $0.id == id }) else { return }
        config.savedLooks[index].name = trimmed
    }

    func deleteLook(_ id: UUID) {
        config.savedLooks.removeAll { $0.id == id }
    }

    /// Dresses a scope in a saved look.
    func applyLook(_ id: UUID, to scope: StyleScope) {
        guard let look = config.savedLooks.first(where: { $0.id == id }) else { return }
        withAnimation(.snappy(duration: 0.35)) {
            dress(scope, in: look.style)
        }
    }

    /// Puts a saved look back where it was made.
    func applyLook(_ id: UUID) {
        guard let look = config.savedLooks.first(where: { $0.id == id }) else { return }
        applyLook(id, to: look.origin.map { .segment($0) } ?? .global)
    }
}

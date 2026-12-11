import Testing
@testable import PerformanceAppCore

@Suite("ThemeCatalog")
struct ThemeCatalogTests {

    private func palettes(_ t: ThemeDefinition) -> [(String, ThemePalette)] {
        var out = [("\(t.id) dark", t.dark)]
        if let l = t.light { out.append(("\(t.id) light", l)) }
        return out
    }

    @Test func idsAreUnique() {
        let ids = ThemeCatalog.all.map(\.id)
        #expect(Set(ids).count == ids.count)
    }

    @Test func theElevenExpectedThemesExist() {
        let names = Set(ThemeCatalog.all.map(\.name))
        let expected: Set<String> = ["Default", "Dracula", "Monokai", "Tokyo Night", "Nord", "One Dark",
                                     "Catppuccin", "Gruvbox", "Solarized", "GitHub", "Rosé Pine"]
        #expect(names == expected)
    }

    @Test func onlyTheFiveDarkThemesAreDarkOnly() {
        let darkOnly = Set(ThemeCatalog.all.filter(\.isDarkOnly).map(\.id))
        #expect(darkOnly == ["dracula", "monokai", "tokyo-night", "nord", "one-dark"])
    }

    @Test func defaultThemeExistsAndHasBothAppearances() {
        let d = ThemeCatalog.theme(id: ThemeCatalog.defaultID)
        #expect(d.id == "default")
        #expect(d.light != nil)
    }

    @Test func anUnknownIdFallsBackToDefault() {
        #expect(ThemeCatalog.theme(id: "no-such-theme").id == "default")
        #expect(ThemeCatalog.theme(id: "").id == "default")
    }

    @Test func textIsReadableOnEveryThemesSurfaces() {
        for theme in ThemeCatalog.all {
            for (name, p) in palettes(theme) {
                #expect(ThemeContrast.ratio(p.inkPrimary, p.card) >= 7, "\(name): primary on card")
                #expect(ThemeContrast.ratio(p.inkPrimary, p.background) >= 7, "\(name): primary on background")
                #expect(ThemeContrast.ratio(p.inkSecondary, p.card) >= 4.5, "\(name): secondary on card")
                #expect(ThemeContrast.ratio(p.inkSecondary, p.background) >= 4.5, "\(name): secondary on background")
                // Tertiary is real text (chart axis labels), not decoration.
                #expect(ThemeContrast.ratio(p.inkTertiary, p.card) >= 3, "\(name): tertiary on card")
            }
        }
    }

    @Test func accentsAndSeverityColoursStandOutFromTheCard() {
        for theme in ThemeCatalog.all {
            for (name, p) in palettes(theme) {
                for (label, color) in p.accentsAndSeverity {
                    #expect(ThemeContrast.ratio(color, p.card) >= 3, "\(name): \(label) on card")
                }
            }
        }
    }

    @Test func aDarkOnlyThemeForcesDarkWhateverTheUserChose() {
        let dracula = ThemeCatalog.theme(id: "dracula")
        for choice in [AppearanceChoice.system, .light, .dark] {
            #expect(dracula.effectiveAppearance(user: choice) == .dark)
        }
    }

    @Test func aPairedThemeFollowsTheUsersChoice() {
        let gh = ThemeCatalog.theme(id: "github")
        for choice in [AppearanceChoice.system, .light, .dark] {
            #expect(gh.effectiveAppearance(user: choice) == choice)
        }
    }

    @Test func aDarkOnlyThemeUsesItsDarkPaletteInLightMode() {
        let nord = ThemeCatalog.theme(id: "nord")
        #expect(nord.palette(isDark: false) == nord.dark)
    }

    @Test func contrastRatioMatchesKnownValues() {
        #expect(abs(ThemeContrast.ratio(0xFFFFFF, 0x000000) - 21) < 0.01)
        #expect(abs(ThemeContrast.ratio(0x777777, 0xFFFFFF) - 4.48) < 0.05)
        #expect(ThemeContrast.ratio(0x123456, 0x123456) == 1)
    }
}

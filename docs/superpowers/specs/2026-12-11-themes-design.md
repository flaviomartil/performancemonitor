# Developer themes

## Intent and why
The dashboard look (see 2026-12-10-ui-revamp-design.md) is one fixed palette. Developers are attached to their editor palettes; the owner wants the most popular ones selectable, so the app can match the rest of their desk.

## Goals
- A theme picker in Settings → General with colour swatches; remembered; applies instantly to every window.
- Themes: Dracula, Monokai, Tokyo Night, Nord, One Dark (dark-only); Catppuccin (Mocha/Latte), Gruvbox, Solarized, GitHub, Rosé Pine (Dawn) (light/dark pairs); plus "Default", which is exactly today's look.
- Every theme defines every token: 3 surfaces, 3 ink levels, hairline, 10 metric accents, 4 severity colours.

## Non-goals / anti-goals
- No user-made themes, no importing editor theme files, no change to the menu bar icon drawing (it follows macOS).
- No per-view edits: all colour already flows through `DS` tokens.
- No unreadable theme: contrast is tested, not eyeballed.
- No idle-CPU regression: switching is a settings write, nothing runs continuously.

## Decision: the theme wins over Appearance (owner-approved)
Dark-only themes always make the app dark. Paired themes follow System/Light/Dark. Under a dark-only theme the Appearance row is disabled and says it is set by the theme. Stored appearance choice is kept untouched, so it applies again when the user returns to a paired theme.

## Approaches
- **A (chosen):** palettes are pure data in Core; `DS` tokens read the active theme when drawn; roots re-identify on theme change. No view changes.
- B: pass a theme via the SwiftUI environment. Touches ~190 call sites and every view signature for the same result.

## Design
- Core: `ThemePalette`, `ThemeDefinition` (id, name, dark, optional light), `ThemeCatalog`, `ThemeContrast.ratio`, `AppearanceChoice`, `ThemeDefinition.effectiveAppearance(user:)`.
- App: `ActiveTheme` holds the current definition; `DS` colours resolve from it per appearance; `SettingsStore.appTheme` (key `appTheme`, default `default`) updates it and re-applies appearance; a `.themed(settings)` modifier on each root view re-identifies it on change; `ThemePickerSection` in Settings → General.
- Palettes are approximations of the published ones, nudged where needed to meet the contrast floors.

## Tests (Core)
Unique ids; "default" exists; the eleven names exist; dark-only set is exactly the five; per palette: primary ≥7:1 and secondary ≥4.5:1 on card, primary ≥7:1 on background, tertiary ≥2.5:1, accents and severity ≥3:1 on card; unknown id falls back to default; effective appearance rule.

## Left to the builder
Exact hex values (within the contrast floors), chip layout of the picker.

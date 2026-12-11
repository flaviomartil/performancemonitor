# UI revamp: sleek dark pro dashboard

## Intent and why
Performance Monitor's UI is clean but generic: flat, equal-weight cards, stock system colors, tiny captions, no motion. The owner wants it to feel like a sleek, dark, professional dashboard. Visual polish is the goal; behavior and metrics stay the same.

## Goals
- One coherent design system (tokens + shared components) used by every window: overview popover, floating panel, the eight detail windows, Settings, onboarding.
- Clear hierarchy: big tabular value as the hero, small label, live sparkline or ring.
- Dark-first look: near-black layered surfaces, hairline gradient borders, one accent per metric with a restrained glow.
- Tasteful motion: numeric-text transitions, spring press/hover states, chart entry. All of it respects Reduce Motion.
- Accessibility kept or improved: existing VoiceOver labels/values stay, contrast stays at or above AA for text, severity is never conveyed by color alone.

## Non-goals
- No changes to samplers, MetricsEngine logic, persistence, localization keys' meaning or the menu bar renderer.
- No new features, no new dependencies.
- No light-mode design.

## Anti-goals (failure even if it compiles)
- Higher idle CPU. Idle cost is a selling point (1.86% on M3 Pro). No continuous animations, blur-heavy layers redrawn every second or per-frame timers. Animate only on value change.
- Neon or "gamer" excess. Glow is subtle, used on the chart line and the ring only.
- Broken layouts in the 7 supported languages (longer German/French strings) or at larger Dynamic Type sizes.

## Constraints
- SwiftUI, macOS 14+, Swift Charts, SwiftPM. Existing tests (`swift test`) must keep passing; the build must stay warning-neutral.
- Popover width stays 380pt; card sizes may change but the popover must remain compact.
- Existing user settings (panel order, hidden panels, card chart style area/gauge) keep working.
- Strings stay localized via `String(localized:)`; no new hard-coded user-facing text.

## Approaches considered
- A. Popover only: fast and low risk, but the detail windows would clash with it.
- B. Design system + popover + detail windows.
- **C (chosen by owner). B plus Settings and onboarding.** Fully uniform. Settings is large (1,275 lines) but mostly standard controls, so the work there is theming and shared containers rather than rewrites.

## Decisions
1. **Force dark appearance** on the app's own windows (my call; the owner was asked and did not object). One look, no half-adapted light mode. The menu bar readout is unaffected; it keeps following the system as in 1.3.1.
2. **Design tokens in `Theme.swift`:** surface levels (background, card, raised), hairline border gradient, text levels, per-metric accent plus its glow color, severity colors (green/amber/orange/red tuned for dark), radii, spacing, and type styles (rounded, monospaced digits for values).
3. **Shared components:** `DashCard` (surface, border, hover/press), `HeroValue` (numeric-text transition), `RingGauge` (gradient arc, soft glow), `GlowSparkline` (built on `MetricChart`, gradient fill, "now" dot), and a themed section header and stat row.
4. **Apply in order:** tokens and components, overview and verdict banner, floating panel, detail windows via `DetailShared.swift`, Settings, onboarding.
5. **Thermal and Battery cards** get the same structure as chart cards (hero value, secondary row) so the grid is visually consistent.
6. **Motion:** `contentTransition(.numericText)`, short spring on press/hover, chart draw-in on first appearance only. Everything gated on `accessibilityReduceMotion`.

## Left to the builder
Exact hex values and spacing numbers (within the token structure above), detail-window layouts beyond the shared components, how Settings tabs are skinned, icon choices.

## Verification
`swift build` and `swift test` pass; launch the app and capture screenshots of the popover, each detail window, Settings and onboarding; compare idle CPU before and after with the existing benchmark approach (or Activity Monitor over a few minutes) to confirm no regression.

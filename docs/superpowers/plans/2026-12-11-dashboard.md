# Dashboard Implementation Plan

**Goal:** A fullscreen-capable all-metrics dashboard window. **Spec:** docs/superpowers/specs/2026-12-11-dashboard-design.md
**Constraints:** no Claude mention in commits; tests via `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test`; strings localized in 7 languages; no new data sources; hidden windows hold no view tree.
**Review focus:** sampler gating with detail window + dashboard open together; idle CPU while the dashboard is visible (measure); full screen on a second display; theme switch while open; small window / many hidden panels / missing data (no battery, no temps).

### Task 1: ViewerGate (tests first) + engine integration
Core `ViewerGate` + tests; engine uses it so `visiblePanels` is the union; `setDashboardVisible(_:)`.
### Task 2: Window shell
Scene, `DashboardView` header + adaptive grid + scale, window configuration, keep-on-top, popover entry, strings.
### Task 3: Tiles
Eight tiles with the extra detail.
### Task 4: Verify and finish
Render at 1920×1080 and 3000×1700; measure idle CPU with the window visible vs hidden; changelog; fresh review; fix pass.

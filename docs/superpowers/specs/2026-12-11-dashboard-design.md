# Dashboard window

## Intent and why
A big, all-metrics dashboard for a second monitor, glanced at while working on the main screen. The small always-on-top panel and the popover stay as they are; this is a new window with room to breathe, in the dashboard look and the active theme.

## Decision (owner-approved): a window, not a panel
A standard resizable window with the macOS full-screen button, so it can take a whole display as its own Space. Optional "Keep on top" while windowed. It does not float over other apps' full-screen Spaces (the small panel does that). Used mostly on a second monitor.

## Goals
- Every metric visible at once, no scrolling at normal sizes: CPU, Memory, Disk, Network, GPU & Displays, Thermal, Battery, Bluetooth, in the user's panel order, honouring hidden panels.
- More real estate used well: full charts with axes, extra detail per tile (per-core usage, memory breakdown, volumes, latency, per-sensor temperatures, devices), top processes for CPU and Memory.
- Readable from a distance: type and charts scale up with the window (about 1× at 1400pt wide up to about 1.8× in full screen).
- Reopens on the screen and at the size it was left; remembers "Keep on top".
- Reachable from the popover; follows the theme and Appearance.

## Non-goals / anti-goals
- No new data sources or sampling; same engine, same functionality.
- Not a replacement for the detail windows (no drill-down tabs, no process kill, no history).
- Must not leave samplers running when hidden, closed or covered: the content unmounts like every other window.
- Must not break detail windows: closing one must not stop sampling the dashboard needs (and vice versa).

## Approach
- New `Window(id: "dashboard")` scene → `DashboardView` (header, verdict, adaptive tile grid, `scale` from window size), tiles in `DashboardTiles.swift` built on `DashCard`, `HeroValue`, `MetricChart`, `DashBar`.
- Visibility: `WindowVisibilityAccessor` as every other window. The engine's visible-panel set becomes the union of two sources (detail windows, dashboard) via a small tested `ViewerGate` in Core, so one source closing cannot switch off the other's samplers.
- Window chrome: transparent title bar, `.fullScreenPrimary`, frame autosave name, optional `.floating` level.

## Tests
Core `ViewerGate`: union of sources, closing one keeps visible, transitions reported once, idempotent sets.

## Left to the builder
Tile internals, exact sizes and breakpoints, icon for the popover entry.

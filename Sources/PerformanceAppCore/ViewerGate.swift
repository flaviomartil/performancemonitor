/// Who is looking at what, so work that only matters while something is on
/// screen can stop the moment nothing is.
///
/// A thing is visible while *any* source is showing it. That matters once two
/// windows can show the same metric: a plain set would let the first one to
/// close switch off the samplers the other still needs.
public enum ViewerSource: Hashable, Sendable {
    /// A detail window for one metric.
    case detail
    /// The all-metrics dashboard.
    case dashboard
}

public struct ViewerGate<Item: Hashable> {
    private var viewers: [Item: Set<ViewerSource>] = [:]

    public init() {}

    public func isVisible(_ item: Item) -> Bool {
        !(viewers[item]?.isEmpty ?? true)
    }

    /// Whether this one source is showing `item`. For work only one kind of
    /// window needs: a dashboard tile that does not show per-process rates has no
    /// use for the sampler that produces them.
    public func isVisible(_ item: Item, source: ViewerSource) -> Bool {
        viewers[item]?.contains(source) ?? false
    }

    /// Records that `source` is now showing, or no longer showing, `item`.
    /// Returns true only when that changed whether `item` is visible at all,
    /// which is the moment samplers need starting or stopping.
    @discardableResult
    public mutating func set(_ visible: Bool, item: Item, source: ViewerSource) -> Bool {
        let was = isVisible(item)
        var sources = viewers[item] ?? []
        if visible { sources.insert(source) } else { sources.remove(source) }
        viewers[item] = sources.isEmpty ? nil : sources
        return was != isVisible(item)
    }
}

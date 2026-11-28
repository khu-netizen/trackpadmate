/// Where on the pad a gesture happened: four small corners, four thin edge strips, and
/// the large center. Corners and edges are found by feel (the pad's physical boundary), so
/// they stay small; the center keeps everything else. Bindings match a zone, or anywhere.
public enum TrackpadZone: String, Codable, CaseIterable, CustomStringConvertible {
    /// No zone qualifier: the binding answers everywhere on the pad.
    case anywhere
    case center
    case topLeft, top, topRight
    case left, right
    case bottomLeft, bottom, bottomRight

    public var description: String {
        switch self {
        case .anywhere: return "anywhere"
        case .center: return "center"
        case .topLeft: return "top left"
        case .top: return "top"
        case .topRight: return "top right"
        case .left: return "left"
        case .right: return "right"
        case .bottomLeft: return "bottom left"
        case .bottom: return "bottom"
        case .bottomRight: return "bottom right"
        }
    }
}

/// Zone sizes in normalized trackpad units (0...1 across/along the pad). Corners are squares
/// of edge `corner`; the top/bottom strips run `topBottom` deep and the side strips `sides`
/// deep, both excluding the corners; everything else is the center.
public struct TrackpadZoneSizes: Equatable {
    public var corner: Double
    public var topBottom: Double
    public var sides: Double

    public init(corner: Double = 0.1, topBottom: Double = 0.125, sides: Double = 0.1) {
        self.corner = corner
        self.topBottom = topBottom
        self.sides = sides
    }

    /// The zone covering these points (their centroid). Empty: unknown.
    public func zone(covering points: [(x: Double, y: Double)]) -> TrackpadZone {
        guard !points.isEmpty else { return .anywhere }
        let n = Double(points.count)
        let x = points.map(\.x).reduce(0, +) / n
        let y = points.map(\.y).reduce(0, +) / n
        return zone(at: (x, y))
    }

    /// Classify a touch point. Origin bottom-left (MultitouchSupport), so top is high y.
    /// Corners win where they overlap the strips, then top/bottom over the sides, then center.
    public func zone(at point: (x: Double, y: Double)) -> TrackpadZone {
        let (x, y) = point
        let cornerLeft = x < corner, cornerRight = x > 1 - corner
        let cornerTop = y > 1 - corner, cornerBottom = y < corner
        if cornerLeft && cornerTop { return .topLeft }
        if cornerRight && cornerTop { return .topRight }
        if cornerLeft && cornerBottom { return .bottomLeft }
        if cornerRight && cornerBottom { return .bottomRight }
        if y > 1 - topBottom { return .top }
        if y < topBottom { return .bottom }
        if x < sides { return .left }
        if x > 1 - sides { return .right }
        return .center
    }
}

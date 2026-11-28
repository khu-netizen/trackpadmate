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

/// Zone sizes as fractions of the pad's height (physical units): corners are squares of
/// edge `corner`, the top/bottom strips `topBottom` deep, the side strips `sides` deep.
/// Horizontal extents scale by the pad's aspect at classification time.
public struct TrackpadZoneSizes: Equatable {
    public var corner: Double
    public var topBottom: Double
    public var sides: Double

    public init(corner: Double = 0.125, topBottom: Double = 0.1, sides: Double = 0.1) {
        self.corner = corner
        self.topBottom = topBottom
        self.sides = sides
    }

    /// The zone covering these points (their centroid). Empty: unknown.
    public func zone(covering points: [(x: Double, y: Double)], aspect: Double = 1) -> TrackpadZone {
        guard !points.isEmpty else { return .anywhere }
        let n = Double(points.count)
        let x = points.map(\.x).reduce(0, +) / n
        let y = points.map(\.y).reduce(0, +) / n
        return zone(at: (x, y), aspect: aspect)
    }

    /// Classify a touch point (`aspect`: pad width over height). The strips end at the
    /// corner squares, so a point is a corner, else at most one edge, else the center —
    /// disjoint by construction while the strips stay within the corners. Origin
    /// bottom-left (MultitouchSupport), so top is high y.
    public func zone(at point: (x: Double, y: Double), aspect: Double = 1) -> TrackpadZone {
        let a = max(aspect, 0.01)
        let px = point.x * a, py = point.y
        if px < corner, py > 1 - corner { return .topLeft }
        if px > a - corner, py > 1 - corner { return .topRight }
        if px < corner, py < corner { return .bottomLeft }
        if px > a - corner, py < corner { return .bottomRight }
        let pastCornersX = px >= corner && px <= a - corner
        let pastCornersY = py >= corner && py <= 1 - corner
        if py > 1 - topBottom, pastCornersX { return .top }
        if py < topBottom, pastCornersX { return .bottom }
        if px < sides, pastCornersY { return .left }
        if px > a - sides, pastCornersY { return .right }
        return .center
    }
}

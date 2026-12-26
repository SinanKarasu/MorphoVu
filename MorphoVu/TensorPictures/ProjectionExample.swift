/// What the Projections tab can show, and the words that go with it.
nonisolated enum ProjectionExample: Hashable, CaseIterable, Identifiable, Sendable {
    case sphere(SphereProjection)
    case torusInversion

    static let allCases = SphereProjection.allCases.map(Self.sphere) + [.torusInversion]

    var id: Self { self }

    var title: String {
        switch self {
        case .sphere(let projection): projection.title
        case .torusInversion: "Inversion"
        }
    }

    var heading: String {
        switch self {
        case .sphere: "Projections of a Sphere"
        case .torusInversion: "Inversion of a Torus"
        }
    }

    var summary: String {
        switch self {
        case .sphere(let projection): projection.summary
        case .torusInversion:
            "Keeps angles. Every circle stays a circle, and the torus becomes a Dupin cyclide."
        }
    }

    /// Names of the two ends, and of going from one to the other.
    var ends: (start: String, end: String) {
        switch self {
        case .sphere: ("Sphere", "Plane")
        case .torusInversion: ("Torus", "Cyclide")
        }
    }

    var action: String {
        switch self {
        case .sphere: "Unroll"
        case .torusInversion: "Invert"
        }
    }

    var fullSize: (enter: String, leave: String) {
        switch self {
        case .sphere: ("Stand on the Map", "Leave the Map")
        case .torusInversion: ("See It Full Size", "Leave Full Size")
        }
    }

    var markedRange: ClosedRange<Double> {
        switch self {
        case .sphere: 0...110
        case .torusInversion: 0...180
        }
    }

    var markedPlace: String {
        switch self {
        case .sphere: "from the point of contact"
        case .torusInversion: "along the ring"
        }
    }

    /// Height that belongs in the middle of a window, and the lowest height reached,
    /// which belongs on the floor.
    var middle: Float {
        switch self {
        case .sphere: 0.6
        case .torusInversion: 0
        }
    }

    var bottom: Float {
        switch self {
        case .sphere: 0
        case .torusInversion: -1.05
        }
    }

    /// Greatest distance from the origin at any stage.
    var reach: Float {
        switch self {
        case .sphere: Float(SphereProjectionPicture.largestRadius)
        case .torusInversion: 2.8
        }
    }

    /// Where it stands at full size, seen from the viewer's feet. To the left, so that it
    /// does not hide the controls. The sphere comes closer because the viewer should end
    /// up on its map.
    var standpoint: SIMD3<Float> {
        switch self {
        case .sphere: [-1.9, 0.02 - bottom, -2]
        case .torusInversion: [-2.8, 0.02 - bottom, -3.6]
        }
    }
}

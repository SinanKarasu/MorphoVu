import Foundation
import Observation

/// Shared by the window, the volume and the immersive space, so all show one picture.
@MainActor
@Observable
final class ProjectionLabState {
    var example: ProjectionExample = .sphere(.stereographic) {
        didSet { markedDegrees = min(markedDegrees, example.markedRange.upperBound) }
    }
    /// 0 is the sphere or torus, 1 what it turns into.
    var progress = 0.0
    /// Position of the marked circle.
    var markedDegrees = 60.0
    private(set) var isPlaying = false

#if os(visionOS)
    var hidesRoom = false
    var isImmersed = false
#endif

    @ObservationIgnored private var sphereMaps: [SphereProjection: SphereProjectionMap] = [:]
    @ObservationIgnored private var torusMap: TorusInversionMap?
    @ObservationIgnored private var playback: Task<Void, Never>?

    private var markedAngle: Double { markedDegrees * .pi / 180 }
    private var curving: Double { 1 - progress }
    private var strength: Double { progress * TorusInversionMap.greatestStrength }

    /// Nil if the formula cannot be compiled, which the tests rule out.
    private func sphereMap(_ projection: SphereProjection) -> SphereProjectionMap? {
        if let map = sphereMaps[projection] { return map }
        let map = try? SphereProjectionMap(projection)
        sphereMaps[projection] = map
        return map
    }

    private var inversion: TorusInversionMap? {
        if torusMap == nil { torusMap = try? TorusInversionMap() }
        return torusMap
    }

    var diagram: SpatialDiagram {
        switch example {
        case .sphere(let projection):
            sphereMap(projection).map {
                SphereProjectionPicture.diagram(of: $0, curving: curving, probeAngle: markedAngle)
            } ?? SpatialDiagram()
        case .torusInversion:
            inversion?.diagram(strength: strength, markedAngle: markedAngle) ?? SpatialDiagram()
        }
    }

    var stretch: Stretch? {
        switch example {
        case .sphere(let projection):
            sphereMap(projection)?.frame(angle: markedAngle, longitude: SphereProjectionPicture.probeLongitude,
                                         curving: curving)?.stretch
        case .torusInversion:
            inversion?.markedFrame(along: markedAngle, strength: strength)?.stretch
        }
    }

    /// Goes to the other end and back, slowing down at both ends, until stopped.
    func togglePlayback() {
        if isPlaying { return stop() }
        isPlaying = true
        var phase = acos(1 - 2 * progress)
        var last = ContinuousClock.now
        playback = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(33))
                guard let self, !Task.isCancelled else { return }
                let now = ContinuousClock.now
                phase += Double((now - last) / .seconds(1)) * .pi / 6
                last = now
                progress = (1 - cos(phase)) / 2
            }
        }
    }

    func stop() {
        playback?.cancel()
        playback = nil
        isPlaying = false
    }
}

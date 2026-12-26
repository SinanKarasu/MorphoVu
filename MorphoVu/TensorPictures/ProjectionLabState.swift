import Foundation
import Observation

/// Shared by the window, the volume and the immersive space, so all show one picture.
@MainActor
@Observable
final class ProjectionLabState {
    var projection: SphereProjection = .stereographic
    /// 0 is the sphere, 1 the plane.
    var flatness = 0.0
    /// Degrees from the point of contact.
    var probeDegrees = 60.0
    private(set) var isPlaying = false

#if os(visionOS)
    var hidesRoom = false
    var isImmersed = false
#endif

    @ObservationIgnored private var maps: [SphereProjection: SphereProjectionMap] = [:]
    @ObservationIgnored private var playback: Task<Void, Never>?

    var curving: Double { 1 - flatness }

    /// Nil if the formula cannot be compiled, which the tests rule out.
    var map: SphereProjectionMap? {
        if let map = maps[projection] { return map }
        let map = try? SphereProjectionMap(projection)
        maps[projection] = map
        return map
    }

    var diagram: SpatialDiagram {
        guard let map else { return SpatialDiagram() }
        return SphereProjectionPicture.diagram(of: map, curving: curving, probeAngle: probeDegrees * .pi / 180)
    }

    var stretch: Stretch? {
        map?.frame(angle: probeDegrees * .pi / 180, longitude: SphereProjectionPicture.probeLongitude,
                   curving: curving)?.stretch
    }

    /// Unrolls and rolls up again, slowing down at both ends, until stopped.
    func togglePlayback() {
        if isPlaying { return stop() }
        isPlaying = true
        var phase = acos(1 - 2 * flatness)
        var last = ContinuousClock.now
        playback = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(33))
                guard let self, !Task.isCancelled else { return }
                let now = ContinuousClock.now
                phase += Double((now - last) / .seconds(1)) * .pi / 6
                last = now
                flatness = (1 - cos(phase)) / 2
            }
        }
    }

    func stop() {
        playback?.cancel()
        playback = nil
        isPlaying = false
    }
}

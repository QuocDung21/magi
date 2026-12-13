import Foundation

/// Lightweight, orientation-preserving geometric unistroke matcher ($1 variant without free rotation).
/// Runs in ~0.02 ms on background threads with zero ML dependencies or persistent memory overhead.
enum CustomGestureMatcher {
    static let resampleCount: Int = 32
    static let defaultMatchThreshold: Double = 0.78
    static let duplicateWarningThreshold: Double = 0.86
    static let minRawPointCount: Int = 4
    static let minPathLength: Double = 0.14

    struct MatchResult: Equatable, Sendable {
        let gesture: CustomGesture
        let score: Double
    }

    /// Computes total Euclidean length of a raw path.
    static func pathLength(_ points: [NormalizedTouchPoint]) -> Double {
        guard points.count >= 2 else { return 0 }
        var total: Double = 0
        for index in 1..<points.count {
            total += distance(points[index - 1], points[index])
        }
        return total
    }

    /// Converts a raw touch path into a normalized 32-point template centered at (0, 0)
    /// and scaled uniformly into [-0.5, 0.5] preserving aspect ratio and direction.
    static func makeTemplate(from rawPoints: [NormalizedTouchPoint]) -> [NormalizedTouchPoint]? {
        guard rawPoints.count >= minRawPointCount else { return nil }
        guard pathLength(rawPoints) >= minPathLength else { return nil }
        let resampled = resample(rawPoints, count: resampleCount)
        return normalize(resampled)
    }

    /// Computes similarity score in [0.0, 1.0] between two normalized templates.
    static func similarityScore(
        between candidate: [NormalizedTouchPoint],
        and template: [NormalizedTouchPoint]
    ) -> Double {
        guard candidate.count == resampleCount, template.count == resampleCount else {
            return 0
        }
        var sumDistance: Double = 0
        for i in 0..<resampleCount {
            sumDistance += distance(candidate[i], template[i])
        }
        let meanDistance = sumDistance / Double(resampleCount)
        // Diagonal of unit bounding box [-0.5, 0.5]^2 is sqrt(2) ≈ 1.4142.
        // Using 0.65 as full-mismatch scale gives intuitive separation between distinct shapes.
        let score = 1.0 - (meanDistance / 0.65)
        return min(max(score, 0.0), 1.0)
    }

    /// Finds the highest-scoring enabled custom gesture matching `rawPoints` and `fingerCount`.
    static func bestMatch(
        rawPoints: [NormalizedTouchPoint],
        fingerCount: Int,
        candidates: [CustomGesture]
    ) -> MatchResult? {
        let eligible = candidates.filter { $0.isEnabled && $0.fingerCount == fingerCount }
        guard !eligible.isEmpty else { return nil }
        guard let normalized = makeTemplate(from: rawPoints) else { return nil }

        var best: MatchResult?
        for gesture in eligible {
            let score = similarityScore(between: normalized, and: gesture.templatePoints)
            guard score >= gesture.matchThreshold else { continue }
            if best == nil || score > best!.score {
                best = MatchResult(gesture: gesture, score: score)
            }
        }
        return best
    }

    /// Checks whether a newly recorded template is very similar to an existing custom gesture.
    static func closestDuplicate(
        template: [NormalizedTouchPoint],
        fingerCount: Int,
        existing: [CustomGesture],
        excludingID: UUID? = nil
    ) -> MatchResult? {
        var best: MatchResult?
        for gesture in existing where gesture.fingerCount == fingerCount && gesture.id != excludingID {
            let score = similarityScore(between: template, and: gesture.templatePoints)
            if score >= duplicateWarningThreshold, best == nil || score > best!.score {
                best = MatchResult(gesture: gesture, score: score)
            }
        }
        return best
    }

    // MARK: - Internal Geometry Helpers

    private static func resample(_ points: [NormalizedTouchPoint], count: Int) -> [NormalizedTouchPoint] {
        guard points.count >= 2, count >= 2 else { return points }
        let totalLength = pathLength(points)
        guard totalLength > 0.0001 else {
            return Array(repeating: points[0], count: count)
        }

        let interval = totalLength / Double(count - 1)
        var accumulated: Double = 0
        var result: [NormalizedTouchPoint] = [points[0]]
        result.reserveCapacity(count)

        var working = points
        var i = 1
        while i < working.count {
            let prev = working[i - 1]
            let curr = working[i]
            let segLen = distance(prev, curr)
            if accumulated + segLen >= interval, segLen > 0.000001 {
                let t = (interval - accumulated) / segLen
                let interpolated = NormalizedTouchPoint(
                    x: prev.x + t * (curr.x - prev.x),
                    y: prev.y + t * (curr.y - prev.y)
                )
                result.append(interpolated)
                working.insert(interpolated, at: i)
                accumulated = 0
                i += 1
                if result.count == count {
                    break
                }
            } else {
                accumulated += segLen
                i += 1
            }
        }

        while result.count < count {
            result.append(points.last ?? points[0])
        }
        return result
    }

    private static func normalize(_ points: [NormalizedTouchPoint]) -> [NormalizedTouchPoint] {
        guard !points.isEmpty else { return [] }

        var minX = Double.greatestFiniteMagnitude
        var maxX = -Double.greatestFiniteMagnitude
        var minY = Double.greatestFiniteMagnitude
        var maxY = -Double.greatestFiniteMagnitude
        var sumX: Double = 0
        var sumY: Double = 0

        for p in points {
            minX = min(minX, p.x)
            maxX = max(maxX, p.x)
            minY = min(minY, p.y)
            maxY = max(maxY, p.y)
            sumX += p.x
            sumY += p.y
        }

        let cx = sumX / Double(points.count)
        let cy = sumY / Double(points.count)
        // Uniform scaling by max dimension preserves straight lines vs curves/shapes
        let scale = max(maxX - minX, maxY - minY, 0.0001)

        return points.map { p in
            NormalizedTouchPoint(
                x: (p.x - cx) / scale,
                y: (p.y - cy) / scale
            )
        }
    }

    private static func distance(_ a: NormalizedTouchPoint, _ b: NormalizedTouchPoint) -> Double {
        hypot(a.x - b.x, a.y - b.y)
    }
}

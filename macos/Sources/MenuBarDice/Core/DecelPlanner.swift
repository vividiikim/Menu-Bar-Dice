import Foundation

// MARK: - Deceleration planner (spec §7)

enum NearMiss: Int { case exact = 0, short = -1, over = 1 }

struct DecelPlan: Equatable {
    var distance: Double      // d_k, lands exactly on target after near-miss step
    var curveDistance: Double // d_k + delta
    var duration: Double      // T or T'
    var exponent: Double      // p
    var nearMiss: NearMiss
    var withinTimeRatio: Bool
    /// A general in-range exponent candidate existed. False
    /// for the low-speed exception below even when that
    /// exception lands exactly: the two are different facts.
    var candidateExists: Bool
    /// Actual duration / targetTime, always computed (the
    /// low-speed exception used to report a fixed in-range
    /// verdict without ever computing it).
    var timeRatio: Double = 1
    /// The low-speed exception produced this plan.
    var usedLowSpeedFallback: Bool = false
}

enum DecelPlanner {
    static func pickNearMiss(tuning: Tuning) -> NearMiss {
        pickNearMiss(tuning: tuning, randomBelow: { Double.random(in: 0..<$0) })
    }

    /// Same weighted pick with an injectable uniform draw
    /// in 0..<total, so RollEngine tests can force exact /
    /// short / over landings.
    static func pickNearMiss(tuning: Tuning,
                             randomBelow: (Double) -> Double) -> NearMiss {
        // Debug sliders can zero all three weights; random(in: 0..<0)
        // would crash, so fall back to an exact landing.
        let exact = max(0, tuning.nearMissExact)
        let short = max(0, tuning.nearMissShort)
        let over = max(0, tuning.nearMissOver)
        let total = exact + short + over
        guard total > 0 else { return .exact }
        let x = randomBelow(total)
        if x < exact { return .exact }
        if x < exact + short { return .short }
        return .over
    }

    /// r = cells from current position to target cell (0..<N, fractional position aware:
    /// caller passes distance to the next target boundary).
    static func plan(tuning: Tuning, v0: Double, targetTime: Double, cells n: Int,
                     distanceToTarget r: Double, nearMiss: NearMiss) -> DecelPlan {
        let delta = Double(nearMiss.rawValue)
        let cells = max(1, n)
        let targetTime = targetTime.isFinite && targetTime > 0 ? targetTime : 3.5
        let dMin = max(Double(cells) * tuning.decelMinDistanceFactor, 1)
        if v0 < tuning.vMin {
            var d = r
            while d < dMin { d += Double(cells) }
            let duration = max(0.1, (d + delta) * tuning.lastCellDelay)
            let ratio = duration / targetTime
            return DecelPlan(distance: d, curveDistance: d + delta,
                             duration: duration,
                             exponent: 0, nearMiss: nearMiss,
                             withinTimeRatio: ratio >= tuning.tRatioMin
                                 && ratio <= tuning.tRatioMax,
                             candidateExists: false,
                             timeRatio: ratio,
                             usedLowSpeedFallback: true)
        }
        struct Candidate { var d: Double; var p: Double }
        var candidates: [Candidate] = []
        var k = 0
        while k < 10000 {
            let d = r + Double(k * cells)
            if d >= dMin {
                let curve = d + delta
                if curve > 0 {
                    candidates.append(Candidate(d: d, p: v0 * targetTime / curve - 1))
                }
            }
            if d > v0 * targetTime * 4 + Double(cells) * 4 { break }
            k += 1
        }
        let inRange = candidates.filter { $0.p >= tuning.pMin && $0.p <= tuning.pMax }
        if let best = inRange.min(by: { abs($0.p - tuning.pNominal) < abs($1.p - tuning.pNominal) }) {
            return DecelPlan(distance: best.d, curveDistance: best.d + delta,
                             duration: targetTime, exponent: best.p, nearMiss: nearMiss,
                             withinTimeRatio: true, candidateExists: true,
                             timeRatio: 1)
        }
        // No in-range candidate: nearest p, clamp, recompute T'. Target accuracy wins.
        let nearest = candidates.min { a, b in
            func dist(_ p: Double) -> Double { p < tuning.pMin ? tuning.pMin - p : p - tuning.pMax }
            return dist(a.p) < dist(b.p)
        } ?? Candidate(d: {
                // Fallback must stay congruent to the target:
                // smallest r + k*cells that reaches dMin.
                var d = r
                while d < dMin { d += Double(cells) }
                return d
            }(), p: tuning.pNominal)
        let p = min(tuning.pMax, max(tuning.pMin, nearest.p))
        let curve = nearest.d + delta
        let t2 = curve * (p + 1) / v0
        let ratio = targetTime > 0 ? t2 / targetTime : 1
        return DecelPlan(distance: nearest.d, curveDistance: curve, duration: t2,
                         exponent: p, nearMiss: nearMiss,
                         withinTimeRatio: ratio >= tuning.tRatioMin && ratio <= tuning.tRatioMax,
                         candidateExists: false, timeRatio: ratio)
    }

    /// Exact logical position where the track must land. By construction
    /// planStart + distance is a whole cell (the target), but floating
    /// point can leave it a hair below that integer (e.g. 45.99999999999999),
    /// which would floor() to the previous symbol and stall settling.
    /// Snap to the integer; the curve end is exactly one near-miss
    /// step away from it.
    static func finalLogical(planStartLogical: Double, plan: DecelPlan) -> Double {
        (planStartLogical + plan.distance).rounded()
    }
    static func curveEndLogical(planStartLogical: Double, plan: DecelPlan) -> Double {
        finalLogical(planStartLogical: planStartLogical, plan: plan)
            + Double(plan.nearMiss.rawValue)
    }

    /// Fraction of curve distance covered at time t (integral of v0(1-t/T)^p).
    static func curveFraction(t: Double, duration: Double, exponent p: Double) -> Double {
        guard duration > 0 else { return 1 }
        let x = min(1, max(0, t / duration))
        if p == 0 { return x }
        return 1 - pow(1 - x, p + 1)
    }
}

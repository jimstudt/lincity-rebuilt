import SwiftUI

/// Three solid, offset strokes form the chisel tip. Tint the combined mask
/// once so the passes don't darken where they overlap.
struct TutorialInk: View {
    private static let arrowDuration = 0.20

    let arrow: Path
    let ring: Path
    let hasStarted: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let brush = StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round)
        let progress: CGFloat = hasStarted || reduceMotion ? 1 : 0
        let red = colorScheme == .dark ? Color(red: 1, green: 0.43, blue: 0.43)
                                      : Color(red: 0.89, green: 0.08, blue: 0.15)
        red.opacity(colorScheme == .dark ? 0.56 : 0.48)
            .mask {
                ZStack {
                    ForEach(-1...1, id: \.self) { pass in
                        ZStack {
                            InkStroke(line: arrow, progress: progress)
                                .stroke(.white, style: brush)
                                .animation(reduceMotion ? nil : .easeOut(duration: Self.arrowDuration), value: progress)
                            InkStroke(line: ring, progress: progress)
                                .stroke(.white, style: brush)
                                .animation(reduceMotion ? nil : .easeInOut(duration: 0.38).delay(Self.arrowDuration),
                                           value: progress)
                        }
                        .offset(x: CGFloat(pass) * 2, y: CGFloat(pass) * -1)
                    }
                }
            }
    }
}

/// Searches for a curved shaft with a radial approach to the ring.
struct TutorialArrow {
    let arrow: Path
    let ring: Path
    let score: CGFloat

    static func best(from cloud: CGRect, to target: CGRect, in screen: CGRect) -> Self? {
        let center = CGPoint(x: target.midX, y: target.midY)
        let origin = CGPoint(x: cloud.midX, y: cloud.midY)
        let heading = atan2(origin.y - center.y, origin.x - center.x)
        let outline = TutorialCloud(width: cloud.width, height: cloud.height).path(in: cloud)
        let controls = [cloud.minX + 28, cloud.maxX - 28].map { CGPoint(x: $0, y: cloud.midY) }
        let inkBounds = screen.insetBy(dx: 4, dy: 4)
        var best: Self?
        for turn in [0, -0.28, 0.28, -0.54, 0.54] as [CGFloat] {
            let angle = heading + turn
            let ring = ring(around: target, startingAt: angle, in: screen)
            let outward = (ring.joint - center).unit
            // Allow for the chisel tip on both marks. The ring's overlapping
            // tail can sit outside the first joint, especially on a large tile.
            let ringStroke = ring.path.strokedPath(StrokeStyle(lineWidth: 16, lineCap: .round))
            let tip = (0..<16).lazy.map { ring.joint + outward * (8.5 + CGFloat($0) * 0.75) }
                .first { !ringStroke.contains($0) && !ring.path.contains($0) }
            guard let tip else { continue }
            let direct = tip - origin
            let normal = CGPoint(x: -direct.unit.y, y: direct.unit.x)
            let second = tip + outward * min(54, direct.length * 0.23)
            let headLength = min(21, max(15, direct.length * 0.10))
            let head = arrowhead(at: tip, outward: outward, length: headLength)
            guard inkBounds.contains(head.cgPath.boundingBoxOfPath),
                  !headSamples(tip: tip, outward: outward, length: headLength).contains(where: {
                      covered($0, by: outline, controls: controls) || ring.path.contains($0) || ringStroke.contains($0)
                  }) else { continue }

            for curve in [-0.32, 0.32, -0.19, 0.19, -0.08, 0.08] as [CGFloat] {
                let bend = min(65, direct.length * abs(curve)) * (curve < 0 ? -1 : 1)
                let shaft = Cubic(start: origin, first: origin + direct * 0.57 + normal * bend,
                                  second: second, end: tip)
                guard let emergence = shaft.emergence(from: outline, controls: controls, avoiding: ring.path,
                                                       ringStroke: ringStroke),
                      emergence.length >= headLength + 26 else { continue }
                var arrow = shaft.suffix(from: emergence.parameter)
                arrow.addPath(head)
                guard inkBounds.contains(arrow.cgPath.boundingBoxOfPath) else { continue }
                let score = abs(emergence.length - 100) * 0.20
                    + abs(abs(curve) - 0.19) * 20 + abs(turn) * 8
                if best.map({ score < $0.score }) ?? true {
                    best = Self(arrow: arrow, ring: ring.path, score: score)
                }
            }
        }
        return best
    }

    private static func covered(_ point: CGPoint, by outline: Path, controls: [CGPoint]) -> Bool {
        outline.contains(point) || controls.contains { (point - $0).length < 25 }
    }

    private static func arrowhead(at tip: CGPoint, outward: CGPoint, length: CGFloat) -> Path {
        let control = tip + outward * (length * 0.56)
        return Path { path in
            for end in barbs(tip: tip, outward: outward, length: length) {
                path.move(to: tip)
                path.addQuadCurve(to: end, control: control)
            }
        }
    }

    private static func headSamples(tip: CGPoint, outward: CGPoint, length: CGFloat) -> [CGPoint] {
        let control = tip + outward * (length * 0.56)
        return barbs(tip: tip, outward: outward, length: length).flatMap { end in
            (0...6).map { step in
                let t = CGFloat(step) / 6
                return tip.mix(with: control, by: t).mix(with: control.mix(with: end, by: t), by: t)
            }
        }
    }

    private static func barbs(tip: CGPoint, outward: CGPoint, length: CGFloat) -> [CGPoint] {
        let base = atan2(outward.y, outward.x)
        return ([-0.57, 0.68] as [CGFloat]).map { turn in
            tip + CGPoint(x: cos(base + turn), y: sin(base + turn)) * length
        }
    }

    private static func ring(around target: CGRect, startingAt angle: CGFloat, in screen: CGRect)
        -> (path: Path, joint: CGPoint)
    {
        let padding = min(12, max(6, min(target.width, target.height) * 0.34))
        let bounds = target.insetBy(dx: -padding, dy: -padding).intersection(screen.insetBy(dx: 8, dy: 8))
        let radii: [CGFloat] = [1, 1.035, 0.99, 1.06, 0.98, 1.035, 0.985, 1.04, 1.015]
        let joints = radii.indices.map { index in
            let theta = angle + CGFloat(index) * .pi / 4
            let x = cos(theta)
            let y = sin(theta)
            return CGPoint(x: bounds.midX + (x < 0 ? -1 : 1) * pow(abs(x), 0.7) * bounds.width / 2 * radii[index],
                           y: bounds.midY + (y < 0 ? -1 : 1) * pow(abs(y), 0.7) * bounds.height / 2 * radii[index])
        }
        let path = Path { path in
            path.move(to: joints[0])
            for index in 0..<(joints.count - 1) {
                let before = joints[index == 0 ? joints.count - 2 : index - 1]
                let from = joints[index]
                let to = joints[index + 1]
                let after = joints[index + 2 < joints.count ? index + 2 : 1]
                path.addCurve(to: to, control1: from + (to - before) * (1 / 6),
                              control2: to - (after - from) * (1 / 6))
            }
            let end = joints[joints.count - 1]
            let next = joints[1]
            path.addQuadCurve(to: end.mix(with: next, by: 0.39),
                              control: end.mix(with: next, by: 0.21))
        }
        return (path, joints[0])
    }

    private struct Cubic {
        let start: CGPoint
        let first: CGPoint
        let second: CGPoint
        let end: CGPoint

        func emergence(from cloud: Path, controls: [CGPoint], avoiding ring: Path,
                       ringStroke: Path) -> (parameter: CGFloat, length: CGFloat)? {
            let count = 36
            var exit: Int?
            var length: CGFloat = 0
            var previous = start
            for sample in 1...count {
                let current = point(at: CGFloat(sample) / CGFloat(count))
                let inside = TutorialArrow.covered(current, by: cloud, controls: controls)
                if exit != nil {
                    guard !inside else { return nil }
                    length += (current - previous).length
                } else if !inside {
                    exit = sample
                }
                guard !ring.contains(current), !ringStroke.contains(current) else { return nil }
                previous = current
            }
            guard let exit else { return nil }
            // Keep a short portion underneath the cloud so the shaft emerges
            // directly from the outline, even after the brush offsets.
            return (CGFloat(max(0, exit - 3)) / CGFloat(count), length)
        }

        func suffix(from t: CGFloat) -> Path {
            let lastChord = second.mix(with: end, by: t)
            let middle = first.mix(with: second, by: t)
            var path = Path()
            path.move(to: point(at: t))
            path.addCurve(to: end, control1: middle.mix(with: lastChord, by: t), control2: lastChord)
            return path
        }

        private func point(at t: CGFloat) -> CGPoint {
            let a = start.mix(with: first, by: t)
            let b = first.mix(with: second, by: t)
            let c = second.mix(with: end, by: t)
            return a.mix(with: b, by: t).mix(with: b.mix(with: c, by: t), by: t)
        }
    }
}

private extension CGPoint {
    var length: CGFloat { hypot(x, y) }
    var unit: Self { self * (1 / max(length, 0.001)) }

    static func + (lhs: Self, rhs: Self) -> Self { Self(x: lhs.x + rhs.x, y: lhs.y + rhs.y) }
    static func - (lhs: Self, rhs: Self) -> Self { Self(x: lhs.x - rhs.x, y: lhs.y - rhs.y) }
    static func * (point: Self, factor: CGFloat) -> Self { Self(x: point.x * factor, y: point.y * factor) }

    func mix(with other: Self, by amount: CGFloat) -> Self { self + (other - self) * amount }
}

private nonisolated struct InkStroke: Shape {
    let line: Path
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        line.trimmedPath(from: 0, to: progress)
    }
}

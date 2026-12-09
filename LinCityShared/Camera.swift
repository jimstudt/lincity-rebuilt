import CitySimulation
import Foundation

struct Camera {
    var center: CGPoint
    static let normalScale: CGFloat = 30
    var scale = Self.normalScale
    var size: CGSize = .zero
    var minimum: CGFloat { min(size.width, size.height) / 100 }
    var cellSize: CGFloat { max(1, minimum, scale) }
    var focus: Position { Position(min(99, Int(center.x)), min(99, Int(center.y))) }

    init(focus: Position) { center = CGPoint(x: Double(focus.x) + 0.5, y: Double(focus.y) + 0.5) }

    func world(_ p: CGPoint) -> CGPoint {
        CGPoint(
            x: center.x + (p.x - size.width / 2) / cellSize, y: center.y + (p.y - size.height / 2) / cellSize)
    }

    func position(_ p: CGPoint) -> Position? {
        let w = world(p)
        guard w.x >= 0, w.y >= 0, w.x < 100, w.y < 100 else { return nil }
        return Position(Int(w.x), Int(w.y))
    }

    func rect(_ p: Position, side: Int = 1) -> CGRect {
        CGRect(
            x: (CGFloat(p.x) - center.x) * cellSize + size.width / 2,
            y: (CGFloat(p.y) - center.y) * cellSize + size.height / 2,
            width: CGFloat(side) * cellSize, height: CGFloat(side) * cellSize)
    }

    var viewport: CGRect {
        CGRect(
            origin: world(.zero), size: CGSize(width: size.width / cellSize, height: size.height / cellSize))
    }

    mutating func zoom(_ factor: CGFloat, at anchor: CGPoint? = nil) {
        let point = anchor ?? CGPoint(x: size.width / 2, y: size.height / 2)
        let before = world(point)
        scale = min(100, max(minimum, cellSize * factor))
        let after = world(point)
        center.x += before.x - after.x
        center.y += before.y - after.y
        constrain()
    }

    mutating func center(on point: Position) {
        center = CGPoint(x: Double(point.x) + 0.5, y: Double(point.y) + 0.5)
        constrain()
    }

    mutating func resetZoom(at point: CGPoint) {
        guard position(point) != nil else { return }
        center = world(point)
        scale = Self.normalScale
    }

    /// Direct touches and trackpad transforms both use the original anchor and scale.
    /// Zoom limits only affect the displayed frame, never the next input sample.
    struct Pinch {
        private let anchor: CGPoint
        private let initialDistance: CGFloat
        private let initialScale: CGFloat

        init(camera: Camera, at point: CGPoint, initialDistance: CGFloat = 1) {
            anchor = camera.world(point)
            initialScale = camera.cellSize
            self.initialDistance = max(1, initialDistance)
        }

        init(camera: Camera, first: CGPoint, second: CGPoint) {
            self.init(
                camera: camera, at: Self.midpoint(first, second),
                initialDistance: hypot(first.x - second.x, first.y - second.y))
        }

        func update(_ camera: inout Camera, first: CGPoint, second: CGPoint) {
            let midpoint = Self.midpoint(first, second)
            let distance = hypot(first.x - second.x, first.y - second.y)
            update(&camera, magnification: distance / initialDistance, at: midpoint)
        }

        func update(_ camera: inout Camera, magnification: CGFloat, at point: CGPoint) {
            camera.scale = min(100, max(camera.minimum, initialScale * magnification))
            camera.center = CGPoint(
                x: anchor.x - (point.x - camera.size.width / 2) / camera.cellSize,
                y: anchor.y - (point.y - camera.size.height / 2) / camera.cellSize)
            camera.keepFocusOnMap()
        }

        private static func midpoint(_ a: CGPoint, _ b: CGPoint) -> CGPoint {
            CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        }
    }

    mutating func pan(by translation: CGPoint) {
        center.x -= translation.x / cellSize
        center.y -= translation.y / cellSize
        keepFocusOnMap()
    }

    /// Allow margins on touch devices so a near-edge target can stay under the fingers.
    mutating func keepFocusOnMap() {
        center.x = min(100, max(0, center.x))
        center.y = min(100, max(0, center.y))
    }

    mutating func move(x: CGFloat, y: CGFloat) {
        pan(by: CGPoint(x: x, y: y))
        constrain()
    }

    mutating func constrain() {
        let halfWidth = min(50, size.width / (2 * cellSize))
        let halfHeight = min(50, size.height / (2 * cellSize))
        center.x = max(halfWidth, min(100 - halfWidth, center.x))
        center.y = max(halfHeight, min(100 - halfHeight, center.y))
    }

    static func route(from start: Position, to destination: Position, allowsTurns: Bool = true) -> [Position] {
        let end: Position
        if allowsTurns {
            end = destination
        } else if abs(destination.x - start.x) >= abs(destination.y - start.y) {
            end = Position(destination.x, start.y)
        } else {
            end = Position(start.x, destination.y)
        }
        let dx = end.x - start.x
        let dy = end.y - start.y
        var path = [start]
        var x = start.x
        var y = start.y
        for horizontal in [abs(dx) >= abs(dy), abs(dx) < abs(dy)] {
            if horizontal {
                while x != end.x {
                    x += dx.signum()
                    path.append(Position(x, y))
                }
            } else {
                while y != end.y {
                    y += dy.signum()
                    path.append(Position(x, y))
                }
            }
        }
        return path
    }
}

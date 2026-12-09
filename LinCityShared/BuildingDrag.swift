import CitySimulation
import SwiftUI
#if os(macOS)
    import AppKit
#endif

/// All frames use the same window-content coordinates, including when a sidebar is hidden.
final class MapDropArea {
    var map: CGRect
    var controls: CGRect
    var playback: CGRect

    #if os(macOS)
        weak var mapView: NSView?
    #endif

    init(map: CGRect = .zero, controls: CGRect = .zero, playback: CGRect = .zero) {
        self.map = map
        self.controls = controls
        self.playback = playback
    }

    func containsWindowPoint(_ point: CGPoint) -> Bool {
        #if os(macOS)
            if let mapView, let window = mapView.window {
                let local = CGPoint(x: point.x - map.minX, y: point.y - map.minY)
                let screen = window.convertPoint(toScreen: mapView.convert(local, to: nil))
                let frame = window.frame
                // In flipped view coordinates, y == 0 is inside the view.
                return (frame.minX...frame.maxX).contains(screen.x)
                    && (frame.minY...frame.maxY).contains(screen.y)
            }
        #endif
        return true
    }

    func position(at point: CGPoint, camera: Camera) -> Position? {
        guard map.contains(point), !controls.contains(point), !playback.contains(point) else { return nil }
        return camera.position(CGPoint(x: point.x - map.minX, y: point.y - map.minY))
    }
}

struct BuildingDrag {
    let kind: BuildingKind
    let startingPrice: Int
    let location: CGPoint
    let origin: Position?
}

extension Game {
    var previewTool: Tool { drag.map { .build($0.kind) } ?? tool }
    var previewPosition: Position? {
        if let drag { return drag.origin }
        return hover
    }

    func dragBuilding(_ kind: BuildingKind, to location: CGPoint, in area: MapDropArea) {
        guard !dragCancelled, dialog == nil, city.availableTools.contains(kind) else { return }
        guard area.containsWindowPoint(location) else {
            endDragOutsideWindow()
            return
        }
        if city.routePreview != nil { cancelRoute() }
        hover = nil
        let startingPrice = drag?.startingPrice ?? kind.price(at: city.technology.level)
        drag = BuildingDrag(
            kind: kind, startingPrice: startingPrice, location: location,
            origin: area.position(at: location, camera: camera))
    }

    func dropBuilding(_ kind: BuildingKind, at location: CGPoint, in area: MapDropArea) {
        let completed = drag
        drag = nil
        guard let completed, completed.kind == kind, !dragCancelled else { return }
        guard dialog == nil, area.containsWindowPoint(location),
              let point = area.position(at: location, camera: camera) else {
            choose(.inspect)
            return
        }
        if kind.supportsDragRoute {
            planSidebarRoute(kind, at: point)
        } else {
            placeAfterDrag(kind, at: point, startingPrice: completed.startingPrice)
            choose(.inspect)
        }
    }

    func endDragOutsideWindow() {
        dragCancelled = true
        choose(.inspect)
    }

    func cancelBuildingDrag() {
        guard drag != nil else { return }
        dragCancelled = true
        drag = nil
    }
}

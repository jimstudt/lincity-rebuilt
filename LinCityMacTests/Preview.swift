import MetalKit
import SwiftUI
import Testing

@testable import LinCity

@Test("A79, A80 · The native map expands under independently toggled sidebars")
@MainActor func previewWindow() async throws {
    let game = Game(seed: 17)
    let host = NSHostingView(rootView: GameWindow(game: game))
    let window = NSWindow(
        contentRect: NSRect(x: 0, y: 0, width: 1320, height: 810),
        styleMask: [.titled, .resizable, .closable], backing: .buffered, defer: false)
    window.contentView = host
    window.orderFront(nil)
    defer { window.orderOut(nil) }
    try await Task.sleep(for: .milliseconds(450))
    host.layoutSubtreeIfNeeded()
    // AppKit's bitmap cache omits CAMetalLayer contents. Verify frame submission on the
    // actual views, then insert readbacks for the duration of the window capture.
    func surfaces(in view: NSView) -> [MapSurface] {
        if let surface = view as? MapSurface { return [surface] }
        return view.subviews.flatMap { surfaces(in: $0) }
    }
    let maps = surfaces(in: host)
    try #require(maps.count == 2)
    var captures: [NSImageView] = []
    for map in maps {
        // An occluded window can drop a submitted drawable without presenting it.
        // Verify submission here and check GPU completion and pixels offscreen.
        let count = map.submittedFrames
        map.draw()
        #expect(map.submittedFrames > count)
        let pixels = try MapPixels(game, overview: map.overview, scale: Int(window.backingScaleFactor))
        let still = NSImageView(frame: map.bounds)
        still.image = NSImage(cgImage: try pixels.image(), size: map.bounds.size)
        still.imageScaling = .scaleAxesIndependently
        map.addSubview(still)
        captures.append(still)
    }
    let rep = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
    host.cacheDisplay(in: host.bounds, to: rep)
    for still in captures { still.removeFromSuperview() }
    let png = try #require(rep.cgImage)
    Attachment.record(png, named: "MacWindow.png")
    let width = game.camera.size.width
    try #require(width > 0)
    game.show(.pollution)
    game.choose(.build(.farm))
    let focus = game.camera.center
    let zoom = game.camera.cellSize
    let city = game.city
    let constructionWidth: CGFloat = 233
    let inspectorWidth = 286 + NSScroller.scrollerWidth(for: .regular, scrollerStyle: .legacy) + 6
    for (left, right, extra) in [
        (false, true, constructionWidth), (false, false, constructionWidth + inspectorWidth),
        (true, false, inspectorWidth), (true, true, 0),
    ] {
        game.left = left
        game.right = right
        for _ in 0..<50 {
            try await Task.sleep(for: .milliseconds(20))
            if abs(game.camera.size.width - width - extra) < 2 { break }
        }
        #expect(abs(game.camera.size.width - width - extra) < 2)
        #expect(game.camera.center == focus && game.camera.cellSize == zoom)
        #expect(game.layer == .pollution)
        #expect(game.tool == .build(.farm) && game.city == city)
    }
}

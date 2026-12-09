import MetalKit

enum MapRenderError: LocalizedError {
    case unavailable, missingShaders, invalidSprite(String), allocation

    var errorDescription: String? {
        switch self {
        case .unavailable: "A Metal device is required to display the city."
        case .missingShaders: "The app is missing its compiled map shaders."
        case .invalidSprite(let name): "The tile set returned unreadable pixels for \(name)."
        case .allocation: "Metal could not allocate resources for the map."
        }
    }
}

/// The main map and overview share a pipeline, an immutable atlas and the latest cell buffer.
/// Each command buffer retains its inputs until completion, so a new city revision never
/// overwrites memory still being read by the GPU.
final class MapRenderer {
    static let shared = Result { try MapRenderer(tiles: Tiles.defaultTiles.get()) }
    #if DEBUG
    private static let development = Result { try MapRenderer(tiles: Tiles.forChoice(.development).get()) }
    #endif
    static var classic: MapRenderer?

    static func forTileSet(_ choice: TileSetChoice) -> Result<MapRenderer, Error> {
        switch choice {
        case .defaultTiles: shared
        #if DEBUG
        case .development: development
        #endif
        case .classic: classic.map(Result.success) ?? .failure(ClassicTileArchive.Failure.notInstalled)
        }
    }

    let device: MTLDevice
    private let queue: MTLCommandQueue
    private let pipeline: MTLRenderPipelineState
    private let atlas: MapAtlas
    private weak var cachedGame: Game?
    private var revision: UInt64 = 0
    private var cachedCells: MTLBuffer?

    init(tiles: any TileSet) throws {
        guard let device = MTLCreateSystemDefaultDevice(),
            let queue = device.makeCommandQueue()
        else { throw MapRenderError.unavailable }
        let library = try device.makeDefaultLibrary(bundle: .main)
        guard let vertex = library.makeFunction(name: "mapVertex"),
            let fragment = library.makeFunction(name: "mapFragment")
        else { throw MapRenderError.missingShaders }
        let descriptor = MTLRenderPipelineDescriptor()
        descriptor.label = "City map"
        descriptor.vertexFunction = vertex
        descriptor.fragmentFunction = fragment
        descriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        self.device = device
        self.queue = queue
        pipeline = try device.makeRenderPipelineState(descriptor: descriptor)
        atlas = try MapAtlas(device: device, tiles: tiles)
    }

    func cellBuffer(for game: Game) throws -> MTLBuffer {
        if cachedGame === game, revision == game.mapRevision, let cachedCells { return cachedCells }
        let cells = try atlas.cells(for: game.city, layer: game.layer, transitResource: game.transitResource)
        let buffer = cells.withUnsafeBytes { bytes -> MTLBuffer? in
            guard let base = bytes.baseAddress else { return nil }
            return device.makeBuffer(bytes: base, length: bytes.count, options: .storageModeShared)
        }
        guard let buffer else { throw MapRenderError.allocation }
        buffer.label = "City cells"
        cachedGame = game
        revision = game.mapRevision
        cachedCells = buffer
        return buffer
    }

    func render(_ game: Game, overview: Bool, into target: MTLTexture) throws -> MTLCommandBuffer {
        var uniforms = try MapUniforms(game: game, overview: overview, atlas: atlas)
        let cells = try cellBuffer(for: game)
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let command = queue.makeCommandBuffer(),
            let encoder = command.makeRenderCommandEncoder(descriptor: pass)
        else { throw MapRenderError.allocation }
        command.label = overview ? "City overview" : "City map"
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<MapUniforms>.stride, index: 0)
        encoder.setFragmentBuffer(cells, offset: 0, index: 1)
        encoder.setFragmentTexture(atlas.texture, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        return command
    }
}

/// Both surfaces are event-driven. Repainting a paused city consumes no simulation time.
class MapSurface: MTKView {
    let game: Game
    let overview: Bool
    private(set) var submittedFrames: UInt64 = 0
    #if os(macOS)
        private var redrawPending = false
    #endif

    init(game: Game, overview: Bool) {
        self.game = game
        self.overview = overview
        let selected = MapRenderer.forTileSet(game.tileSetChoice)
        super.init(frame: .zero, device: (try? selected.get())?.device)
        colorPixelFormat = .bgra8Unorm
        isPaused = true
        #if os(iOS)
            enableSetNeedsDisplay = true
        #endif
        if case .failure(let error) = selected { showFailure(error) }
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("Create map views with a game.") }

    #if os(macOS)
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            let notifications = NotificationCenter.default
            notifications.removeObserver(self, name: NSWindow.didChangeOcclusionStateNotification, object: nil)
            if let window {
                notifications.addObserver(self, selector: #selector(windowVisibilityChanged(_:)),
                                          name: NSWindow.didChangeOcclusionStateNotification, object: window)
            }
            requestRedraw()
        }

        override func setFrameSize(_ newSize: NSSize) {
            super.setFrameSize(newSize)
            requestRedraw()
        }

        override func viewDidChangeBackingProperties() {
            super.viewDidChangeBackingProperties()
            requestRedraw()
        }

        @objc private func windowVisibilityChanged(_ notification: Notification) {
            requestRedraw()
        }

        func requestRedraw() {
            guard window != nil, !redrawPending else { return }
            redrawPending = true
            // AppKit invalidations can be dropped after a SwiftUI window closes and reopens.
            // Coalesce updates and draw explicitly once SwiftUI has finished laying out the view.
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                redrawPending = false
                guard window?.occlusionState.contains(.visible) == true else { return }
                draw()
            }
        }
    #endif

    override func draw(_ dirtyRect: CGRect) {
        guard bounds.width > 0, bounds.height > 0, let drawable = currentDrawable,
            case .success(let renderer) = MapRenderer.forTileSet(game.tileSetChoice)
        else { return }
        do {
            let command = try renderer.render(game, overview: overview, into: drawable.texture)
            command.present(drawable)
            command.commit()
            submittedFrames &+= 1
        } catch { showFailure(error) }
    }

    private func showFailure(_ error: Error) {
        guard subviews.isEmpty else { return }
        #if os(iOS)
            let label = UILabel()
            label.numberOfLines = 0
            label.text = error.localizedDescription
            label.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        #else
            let label = NSTextField(wrappingLabelWithString: error.localizedDescription)
            label.autoresizingMask = [.width, .height]
        #endif
        label.frame = bounds.insetBy(dx: 16, dy: 16)
        addSubview(label)
    }
}

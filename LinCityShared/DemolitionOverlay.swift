import SwiftUI

struct DemolitionOverlay: View {
    let game: Game

    var body: some View {
        if let selection = game.demolitionPreview {
            let camera = game.camera
            let footprints = selection.sites.compactMap { site in
                site.footprint.first.map {
                    camera.rect($0, side: Int(Double(site.footprint.count).squareRoot()))
                }
            }
            Canvas { context, _ in
                for rect in footprints {
                    let path = Path(rect.insetBy(dx: 0.6, dy: 0.6))
                    context.fill(path, with: .color(.red.opacity(0.28)))
                    context.stroke(path, with: .color(.red), lineWidth: 1.2)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

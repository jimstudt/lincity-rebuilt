import CitySimulation
import SwiftUI

struct TileInspection {
    let point: Position
    let anchor: CGPoint
}

struct TileInspectionOverlay: View {
    let game: Game

    var body: some View {
        GeometryReader { geometry in
            if let inspection = game.inspection {
                InspectionLayout(anchor: inspection.anchor) {
                    SiteDetails(game: game, point: inspection.point)
                        .padding(14)
                        #if os(iOS)
                            .glassEffect(.regular, in: .rect(cornerRadius: 22))
                        #else
                            .background(.regularMaterial, in: .rect(cornerRadius: 16))
                            .shadow(radius: 8)
                        #endif
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("tileInspection")
                }
                .transition(.scale(scale: 0.15, anchor: UnitPoint(
                    x: inspection.anchor.x / max(1, geometry.size.width),
                    y: inspection.anchor.y / max(1, geometry.size.height)
                )).combined(with: .opacity))
            }
        }
        .animation(.snappy(duration: 0.22), value: game.inspection != nil)
        .allowsHitTesting(false)
    }
}

private struct InspectionLayout: Layout {
    let anchor: CGPoint

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let panel = subviews.first else { return }
        #if os(iOS)
            let insets = bounds.insetBy(dx: min(70, bounds.width / 8), dy: 12)
            let gap: CGFloat = 44
        #else
            let insets = bounds.insetBy(dx: 10, dy: 10)
            let gap: CGFloat = 24
        #endif
        let width = min(420, insets.width)
        let size = panel.sizeThatFits(ProposedViewSize(width: width, height: nil))
        let point = CGPoint(x: bounds.minX + anchor.x, y: bounds.minY + anchor.y)
        let left = point.x - insets.minX
        let right = insets.maxX - point.x
        let above = point.y - insets.minY
        let below = insets.maxY - point.y
        var x = point.x - size.width / 2
        var y = point.y - size.height / 2
        if max(left, right) >= size.width + gap {
            x = right >= left ? point.x + gap : point.x - gap - size.width
        } else {
            y = below >= above ? point.y + gap : point.y - gap - size.height
        }
        x = max(insets.minX, min(x, insets.maxX - size.width))
        y = max(insets.minY, min(y, insets.maxY - size.height))
        panel.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(size))
    }
}

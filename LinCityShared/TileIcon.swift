import CitySimulation
import SwiftUI

extension Int {
    var cityDate: String { "Y\(self / 1200 + 1) · M\(self / 100 % 12 + 1) · D\(self % 100 + 1)" }
}

struct TileIcon: View {
    let tile: String
    let tileSet: TileSetChoice

    init(kind: BuildingKind, tileSet: TileSetChoice, constructionTechnology: Int? = nil) {
        tile = constructionTechnology.map { kind.constructionTile(at: $0) } ?? kind.tile
        self.tileSet = tileSet
    }

    var body: some View {
        if let tiles = try? Tiles.forChoice(tileSet).get(), let image = tiles[tile]?.image {
            Image(decorative: image, scale: 1).interpolation(.none).resizable().frame(width: 34, height: 34)
                .clipShape(.rect(cornerRadius: 6)).accessibilityHidden(true)
        }
    }
}


struct TileSetPicker: View {
    let game: Game

    var body: some View {
        Picker("Tile Set", selection: Binding(get: { game.tileSetChoice }, set: game.chooseTileSet)) {
            ForEach(TileSetChoice.allCases, id: \.self) { choice in
                Text(choice.rawValue).tag(choice)
            }
        }
        .pickerStyle(.inline)
    }
}

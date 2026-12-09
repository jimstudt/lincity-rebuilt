import CitySimulation
import Foundation

/// The host keeps this value while playing. Sync can never replace a live simulation.
public struct CitySession: Sendable {
    public var name: String
    public var city: Simulation
    public var focus: Position
    public internal(set) var revision: CityRevision?

    public init(name: String, city: Simulation, revision: CityRevision? = nil) {
        self.revision = revision
        self.name = name
        self.city = city
        focus = city.world.startingFocus
    }
}

public struct CityRevision: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public let cityID: UUID
    public let parents: Set<UUID>
    public let name: String
    public let day: Int
    public let savedAt: Date
    public let device: String
}

public enum SaveError: LocalizedError, Equatable {
    case invalidSave, newerFormat, missingRevision, accountChanged, invalidName, staleConflict

    public var errorDescription: String? {
        switch self {
        case .invalidSave: "This save is damaged or incomplete. Try another revision or download it again."
        case .newerFormat: "This save requires a newer version of LinCity Rebuilt."
        case .missingRevision: "A required revision is missing. Retry sync or open an earlier save."
        case .accountChanged: "Sign in to the original iCloud account to resume syncing this library."
        case .invalidName: "Enter a name for the city."
        case .staleConflict: "The available versions have changed. Review them before choosing."
        }
    }
}

struct SavedCity: Codable, Sendable {
    let revision: CityRevision
    let focus: Position
    let snapshot: SimulationSnapshot

    init(_ session: CitySession, device: String, parents: Set<UUID>) throws {
        let name = session.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw SaveError.invalidName }
        guard session.focus.isOnMap, !device.isEmpty else { throw SaveError.invalidSave }
        revision = CityRevision(
            id: UUID(), cityID: session.revision?.cityID ?? UUID(),
            parents: parents, name: name, day: session.city.day, savedAt: .now, device: device)
        focus = session.focus
        snapshot = try SimulationSnapshot(session.city)
    }

    var session: CitySession {
        var value = CitySession(name: revision.name, city: snapshot.simulation)
        value.focus = focus
        value.revision = revision
        return value
    }
}

/// Choosing “keep both” writes the resolution and the independent copy in one atomic file.
struct SaveTransaction: Codable, Sendable {
    let format: String
    let version: Int
    let cities: [SavedCity]

    init(_ cities: [SavedCity]) {
        format = "org.lincity.save"
        version = 1
        self.cities = cities
    }

    var id: UUID { cities[0].revision.id }

    func encoded() throws -> Data {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        return try encoder.encode(self)
    }

    static func decode(_ data: Data, expectedID: UUID) throws -> Self {
        struct Header: Decodable {
            let format: String
            let version: Int
        }
        let decoder = PropertyListDecoder()
        do {
            let header = try decoder.decode(Header.self, from: data)
            guard header.format == "org.lincity.save" else { throw SaveError.invalidSave }
            if header.version > 1 { throw SaveError.newerFormat }
            guard header.version == 1 else { throw SaveError.invalidSave }
            let transaction = try decoder.decode(Self.self, from: data)
            let cities = transaction.cities
            guard (1...2).contains(cities.count), transaction.id == expectedID else {
                throw SaveError.invalidSave
            }
            if cities.count == 2 {
                guard cities[0].revision.parents.count == 2, cities[1].revision.parents.isEmpty,
                    cities[0].revision.cityID != cities[1].revision.cityID,
                    cities[0].revision.id != cities[1].revision.id
                else { throw SaveError.invalidSave }
            }
            for city in cities {
                let revision = city.revision
                guard city.focus.isOnMap, !revision.device.isEmpty, !revision.name.isEmpty,
                    revision.savedAt.timeIntervalSince1970.isFinite,
                    revision.day == city.snapshot.simulation.day, !revision.parents.contains(revision.id)
                else { throw SaveError.invalidSave }
            }
            return transaction
        } catch is DecodingError {
            throw SaveError.invalidSave
        }
    }
}

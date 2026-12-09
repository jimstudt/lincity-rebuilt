import Foundation

/// A validated simulation boundary. The host owns document identity, camera and sync metadata.
public struct SimulationSnapshot: Codable, Equatable, Sendable {
    public static let format = "org.lincity.CitySimulation"
    public static let schemaVersion = 1
    public static let rulesVersion = 2

    public let simulation: Simulation

    public init(_ city: Simulation) throws {
        try city.validateSnapshot()
        var copy = city
        copy.routePreview = nil
        copy.clock = city.clock.withoutSuspensions
        simulation = copy
    }

    private enum CodingKeys: CodingKey {
        case format, schemaVersion, rulesVersion, simulation
    }

    public func encode(to encoder: any Encoder) throws {
        var fields = encoder.container(keyedBy: CodingKeys.self)
        try fields.encode(Self.format, forKey: .format)
        try fields.encode(Self.schemaVersion, forKey: .schemaVersion)
        try fields.encode(Self.rulesVersion, forKey: .rulesVersion)
        try fields.encode(simulation, forKey: .simulation)
    }

    public init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        guard try fields.decode(String.self, forKey: .format) == Self.format else {
            throw SnapshotError.unrecognizedFormat
        }
        let schema = try fields.decode(Int.self, forKey: .schemaVersion)
        guard schema == Self.schemaVersion else { throw SnapshotError.unsupportedSchema(schema) }
        let rules = try fields.decode(Int.self, forKey: .rulesVersion)
        guard (1...Self.rulesVersion).contains(rules) else { throw SnapshotError.unsupportedRules(rules) }
        simulation = try Simulation(from: fields.superDecoder(forKey: .simulation), allowsLegacyTransportOverflow: rules == 1)
    }
}

public enum SnapshotError: LocalizedError, Equatable, Sendable {
    case unrecognizedFormat
    case unsupportedSchema(Int)
    case unsupportedRules(Int)
    case invalidState(String)

    public var errorDescription: String? {
        switch self {
        case .unrecognizedFormat: "This is not a LinCity Rebuilt snapshot."
        case .unsupportedSchema(let version) where version > SimulationSnapshot.schemaVersion:
            "Snapshot version \(version) requires a newer version of LinCity Rebuilt."
        case .unsupportedSchema(let version):
            "Snapshot version \(version) cannot be migrated by this version of LinCity Rebuilt."
        case .unsupportedRules(let version) where version > SimulationSnapshot.rulesVersion:
            "Simulation rules version \(version) requires a newer version of LinCity Rebuilt."
        case .unsupportedRules(let version):
            "This city requires simulation rules version \(version). Open it in a compatible version of LinCity Rebuilt."
        case .invalidState(let reason): "The city could not be restored. \(reason)"
        }
    }
}

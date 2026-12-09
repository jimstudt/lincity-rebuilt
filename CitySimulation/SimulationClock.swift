/// Converts active play time into whole simulation days, independently of rendering.
public struct SimulationClock: Codable, Equatable, Sendable {
    public enum Speed: String, CaseIterable, Codable, Sendable {
        case slow, medium, fast

        public var defaultYearDuration: Duration {
            switch self {
            case .slow: .seconds(60)
            case .medium: .seconds(20)
            case .fast: .seconds(1)
            }
        }
    }

    public enum Suspension: Sendable {
        case blockingDialog
        case tradeConfiguration
        case routePlanning
    }

    public enum ConfigurationError: Error {
        case nonpositiveYearDuration
    }

    public private(set) var speed: Speed
    public private(set) var isManuallyPaused = false
    public var isPaused: Bool { isManuallyPaused || !suspensions.isEmpty }

    private var suspensions: [Suspension: Int] = [:]

    var withoutSuspensions: Self {
        var copy = self
        copy.suspensions.removeAll()
        return copy
    }
    private var overrides: [Speed: Duration] = [:]

    // Accumulate elapsed time multiplied by days per year. One day is due
    // whenever this reaches a whole year duration, even at submillisecond speeds.
    private(set) var scaledElapsed: Duration = .zero

    public init(speed: Speed = .medium) {
        self.speed = speed
    }

    public func yearDuration(for speed: Speed) -> Duration {
        overrides[speed] ?? speed.defaultYearDuration
    }

    /// Pass nil to restore this speed's default duration.
    public mutating func setYearDuration(_ duration: Duration?, for speed: Speed) throws {
        if let duration, duration <= .zero {
            throw ConfigurationError.nonpositiveYearDuration
        }
        let previous = yearDuration(for: self.speed)
        overrides[speed] = duration
        preserveDayProgress(from: previous)
    }

    public mutating func selectSpeed(_ speed: Speed) {
        let previous = yearDuration(for: self.speed)
        self.speed = speed
        preserveDayProgress(from: previous)
        resume()
    }

    public mutating func pause() {
        isManuallyPaused = true
    }

    public mutating func resume() {
        isManuallyPaused = false
    }

    /// Suspensions can nest, including two dialogs of the same kind.
    public mutating func suspend(for reason: Suspension) {
        suspensions[reason, default: 0] += 1
    }

    public mutating func endSuspension(for reason: Suspension) {
        guard let count = suspensions[reason] else { return }
        suspensions[reason] = count > 1 ? count - 1 : nil
    }

    private mutating func preserveDayProgress(from previous: Duration) {
        let current = yearDuration(for: speed)
        guard current != previous else { return }
        scaledElapsed = current * (scaledElapsed / previous)
    }

    mutating func daysDue(after elapsed: Duration) -> Int {
        guard !isPaused, elapsed > .zero else { return 0 }
        scaledElapsed += elapsed * Simulation.daysPerYear
        let duration = yearDuration(for: speed)
        var days = 0
        while scaledElapsed >= duration {
            scaledElapsed -= duration
            days += 1
        }
        return days
    }
}

extension SimulationClock {
    // A temporary suspension belongs to the open interface on this device.
    private enum CodingKeys: CodingKey {
        case speed, isManuallyPaused, overrides, scaledElapsed
    }

    public init(from decoder: any Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        speed = try fields.decode(Speed.self, forKey: .speed)
        isManuallyPaused = try fields.decode(Bool.self, forKey: .isManuallyPaused)
        overrides = try fields.decode([Speed: Duration].self, forKey: .overrides)
        scaledElapsed = try fields.decode(Duration.self, forKey: .scaledElapsed)

        guard overrides.values.allSatisfy({ $0 > .zero }) else {
            throw DecodingError.dataCorruptedError(
                forKey: .overrides, in: fields, debugDescription: "Year durations must be positive"
            )
        }
        guard scaledElapsed >= .zero, scaledElapsed < yearDuration(for: speed) else {
            throw DecodingError.dataCorruptedError(
                forKey: .scaledElapsed, in: fields, debugDescription: "Invalid partial day"
            )
        }
    }
}

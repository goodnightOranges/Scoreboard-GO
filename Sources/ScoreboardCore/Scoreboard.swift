import Foundation
import Combine

/// Supported scoreboard modes and their regulation period conventions.
public enum Sport: String, Codable, CaseIterable, Identifiable {
    /// A general scoreboard without sport-specific period limits.
    case general
    /// Basketball with four regulation quarters and overtime.
    case basketball
    /// Soccer with two regulation halves and overtime.
    case soccer
    /// Volleyball with set tracking and no game clock.
    case volleyball

    /// Stable identifier used for persistence and SwiftUI selection.
    public var id: String { rawValue }
    /// Display name formatted for the user interface.
    public var name: String { rawValue.capitalized }
    /// Whether this sport uses a countdown clock.
    public var hasClock: Bool { self != .volleyball }
    /// The standard clock duration for a period in seconds, or `nil` for volleyball.
    public var defaultClockDuration: Int? {
        switch self {
        case .general: return 10 * 60
        case .basketball: return 12 * 60
        case .soccer: return 45 * 60
        case .volleyball: return nil
        }
    }
    /// The number of regulation periods, or nil when no limit is imposed.
    public var maximumPeriod: Int? {
        switch self {
        case .basketball: return 4
        case .soccer: return 2
        case .general, .volleyball: return nil
        }
    }
    /// The label used for periods in the user interface.
    public var periodName: String {
        switch self {
        case .basketball: return "Quarter"
        case .soccer: return "Half"
        case .volleyball: return "Set"
        case .general: return "Period"
        }
    }
}

/// The persisted state of a single game, including its deadline-based clock.
public struct Scoreboard: Codable, Equatable {
    /// The sport and period conventions used by this game.
    public var sport: Sport = .general
    /// The home team name displayed by the app.
    public var homeName = "HOME"
    /// The away team name used in saved state and legacy UI text.
    public var awayName = "GUEST"
    /// The home team's current points or score.
    public var homeScore = 0
    /// The away team's current points or score.
    public var awayScore = 0
    /// The number of sets won by the home team.
    public var homeSets = 0
    /// The number of sets won by the away team.
    public var awaySets = 0
    /// The home team's foul count.
    public var homeFouls = 0
    /// The away team's foul count.
    public var awayFouls = 0
    /// The current regulation period, starting at one.
    public private(set) var period = 1
    /// Whether the game is currently in overtime.
    public private(set) var isOvertime = false
    /// The configured period duration in seconds.
    public var duration = 10 * 60
    /// The clock time remaining in seconds.
    public var remainingSeconds = 10 * 60
    /// Whether the deadline-based clock is currently running.
    public var isRunning = false
    /// Absolute clock deadline used to survive pauses in application execution.
    public var endDate: Date?

    /// Creates a general scoreboard with a ten-minute clock.
    public init() {}

    private enum CodingKeys: String, CodingKey {
        case sport, homeName, awayName, homeScore, awayScore, homeSets, awaySets, homeFouls, awayFouls
        case period, isOvertime, duration, remainingSeconds, isRunning, endDate
    }

    /// Restores a saved game, defaulting fields absent from older versions.
    /// Regulation periods are clamped to the selected sport's supported range.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        sport = try container.decodeIfPresent(Sport.self, forKey: .sport) ?? .general
        homeName = try container.decodeIfPresent(String.self, forKey: .homeName) ?? "HOME"
        awayName = try container.decodeIfPresent(String.self, forKey: .awayName) ?? "GUEST"
        homeScore = try container.decodeIfPresent(Int.self, forKey: .homeScore) ?? 0
        awayScore = try container.decodeIfPresent(Int.self, forKey: .awayScore) ?? 0
        homeSets = try container.decodeIfPresent(Int.self, forKey: .homeSets) ?? 0
        awaySets = try container.decodeIfPresent(Int.self, forKey: .awaySets) ?? 0
        homeFouls = try container.decodeIfPresent(Int.self, forKey: .homeFouls) ?? 0
        awayFouls = try container.decodeIfPresent(Int.self, forKey: .awayFouls) ?? 0
        period = try container.decodeIfPresent(Int.self, forKey: .period) ?? 1
        period = max(1, min(period, sport.maximumPeriod ?? Int.max))
        isOvertime = (try container.decodeIfPresent(Bool.self, forKey: .isOvertime) ?? false)
            && sport.maximumPeriod == period
        duration = try container.decodeIfPresent(Int.self, forKey: .duration) ?? sport.defaultClockDuration ?? 600
        remainingSeconds = try container.decodeIfPresent(Int.self, forKey: .remainingSeconds) ?? duration
        isRunning = try container.decodeIfPresent(Bool.self, forKey: .isRunning) ?? false
        endDate = try container.decodeIfPresent(Date.self, forKey: .endDate)
    }

    /// Adjusts a team's score without allowing it to fall below zero.
    /// - Parameters:
    ///   - forHome: Selects the home team when true; otherwise selects the guest team.
    ///   - amount: The signed change to apply.
    public mutating func adjustScore(forHome: Bool, by amount: Int) {
        if forHome {
            homeScore = addingNonnegative(homeScore, amount)
        } else {
            awayScore = addingNonnegative(awayScore, amount)
        }
    }

    private func addingNonnegative(_ value: Int, _ amount: Int) -> Int {
        let (result, overflow) = value.addingReportingOverflow(amount)
        guard overflow else { return max(0, result) }
        return amount > 0 ? Int.max : 0
    }

    /// Advances to the next period or the single overtime after regulation.
    public mutating func nextPeriod() {
        if let maximumPeriod = sport.maximumPeriod, period == maximumPeriod {
            isOvertime = true
            return
        }
        guard period < Int.max else { return }
        period += 1
    }

    /// Returns to the preceding period, including from overtime to regulation.
    public mutating func previousPeriod() {
        if isOvertime {
            isOvertime = false
            return
        }
        guard period > 1 else { return }
        period -= 1
    }

    /// Whether another regulation period or overtime can be selected.
    public var canAdvancePeriod: Bool {
        !isOvertime && (sport.maximumPeriod != nil || period < Int.max)
    }

    /// A compact period label suitable for the period selector.
    public var periodText: String {
        isOvertime ? "OT" : String(period)
    }

    /// A descriptive period label suitable for the clock panel.
    public var periodHeading: String {
        isOvertime ? "OVERTIME" : "\(sport.periodName.uppercased()) \(period)"
    }

    /// Starts a timed sport's clock using a deadline based on the remaining time.
    /// - Parameter now: The current time, injectable for deterministic checks.
    public mutating func start(at now: Date = Date()) {
        guard sport.hasClock, !isRunning, remainingSeconds > 0 else { return }
        isRunning = true
        endDate = now.addingTimeInterval(TimeInterval(remainingSeconds))
    }

    /// Updates the clock to the given time and stops it without resetting it.
    /// - Parameter now: The current time, injectable for deterministic checks.
    public mutating func pause(at now: Date = Date()) {
        updateClock(at: now)
        isRunning = false
        endDate = nil
    }

    /// Recalculates remaining time from the deadline and stops the clock at zero.
    /// - Parameter now: The current time, injectable for deterministic checks.
    public mutating func updateClock(at now: Date = Date()) {
        guard isRunning, let endDate else { return }
        remainingSeconds = max(0, Int(ceil(endDate.timeIntervalSince(now))))
        if remainingSeconds == 0 {
            isRunning = false
            self.endDate = nil
        }
    }

    /// Adjusts the remaining clock time without interrupting an active countdown.
    /// - Parameters:
    ///   - seconds: Signed time adjustment in seconds.
    ///   - now: The current time, injectable for deterministic checks.
    public mutating func adjustClock(by seconds: Int, at now: Date = Date()) {
        guard seconds != 0 else { return }

        if isRunning, let endDate {
            guard endDate > now else {
                remainingSeconds = 0
                isRunning = false
                self.endDate = nil
                return
            }

            let adjustedEndDate = endDate.addingTimeInterval(TimeInterval(seconds))
            guard adjustedEndDate > now else {
                remainingSeconds = 0
                isRunning = false
                self.endDate = nil
                return
            }

            self.endDate = adjustedEndDate
            remainingSeconds = Int(ceil(adjustedEndDate.timeIntervalSince(now)))
            return
        }

        let (adjustedSeconds, overflow) = remainingSeconds.addingReportingOverflow(seconds)
        remainingSeconds = overflow
            ? (seconds > 0 ? Int.max : 0)
            : max(0, adjustedSeconds)
    }

    /// Stops the clock and restores the configured duration.
    public mutating func resetClock() {
        isRunning = false
        endDate = nil
        remainingSeconds = duration
    }

    /// Resets scores, sets, fouls, period, and clock while retaining team names and sport.
    public mutating func resetGame() {
        homeScore = 0
        awayScore = 0
        homeSets = 0
        awaySets = 0
        resetFouls()
        period = 1
        isOvertime = false
        if let defaultDuration = sport.defaultClockDuration {
            duration = defaultDuration
        }
        resetClock()
    }

    /// Selects a new sport and resets the game; selecting the current sport does nothing.
    public mutating func changeSport(to newSport: Sport) {
        guard sport != newSport else { return }
        sport = newSport
        if let defaultDuration = newSport.defaultClockDuration {
            duration = defaultDuration
        }
        resetGame()
    }

    /// Adjusts the home or guest team's sets won without allowing a negative count.
    public mutating func adjustSets(forHome: Bool, by amount: Int) {
        if forHome {
            homeSets = addingNonnegative(homeSets, amount)
        } else {
            awaySets = addingNonnegative(awaySets, amount)
        }
    }

    /// Clears both teams' current points without changing sets won.
    public mutating func resetSetPoints() {
        homeScore = 0
        awayScore = 0
    }

    /// Adjusts the home or guest team's fouls without allowing a negative count.
    public mutating func adjustFouls(forHome: Bool, by amount: Int) {
        if forHome {
            homeFouls = addingNonnegative(homeFouls, amount)
        } else {
            awayFouls = addingNonnegative(awayFouls, amount)
        }
    }

    /// Clears both teams' foul counts without changing the score or clock.
    public mutating func resetFouls() {
        homeFouls = 0
        awayFouls = 0
    }

    /// Formats the remaining clock time as minutes and seconds.
    public var clockText: String {
        String(format: "%02d:%02d", remainingSeconds / 60, remainingSeconds % 60)
    }
}

/// Shares a single persisted game state between all application windows.
public final class ScoreboardStore: ObservableObject {
    /// The current scoreboard state, published to update the user interface.
    @Published public var board: Scoreboard {
        didSet {
            guard board != oldValue, let data = try? JSONEncoder().encode(board) else { return }
            defaults.set(data, forKey: key)
        }
    }

    private let defaults: UserDefaults
    private let key: String

    /// Restores the game and updates a running clock against the supplied time.
    /// - Parameters:
    ///   - defaults: The user defaults instance to use for storage.
    ///   - key: The key under which the scoreboard data is stored.
    ///   - now: The current time, injectable for deterministic checks.
    public init(defaults: UserDefaults = .standard, key: String = "scoreboard.state", now: Date = Date()) {
        self.defaults = defaults
        self.key = key
        if let data = defaults.data(forKey: key),
           var restored = try? JSONDecoder().decode(Scoreboard.self, from: data) {
            restored.updateClock(at: now)
            board = restored
            if let updatedData = try? JSONEncoder().encode(restored) {
                defaults.set(updatedData, forKey: key)
            }
        } else {
            board = Scoreboard()
        }
    }
}
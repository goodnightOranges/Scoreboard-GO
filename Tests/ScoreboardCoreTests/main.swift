import Foundation
import Combine
import ScoreboardCore

// Score adjustments cannot make a team's score negative.
var board = Scoreboard()
precondition(board.duration == 600 && board.remainingSeconds == 600)
board.adjustScore(forHome: true, by: -1)
board.adjustScore(forHome: false, by: 3)
precondition(board.homeScore == 0 && board.awayScore == 3)

// Counter adjustments saturate instead of overflowing at integer limits.
board.adjustScore(forHome: true, by: Int.max)
board.adjustScore(forHome: true, by: 1)
precondition(board.homeScore == Int.max)
board.adjustScore(forHome: true, by: Int.min)
precondition(board.homeScore == 0)
board.adjustSets(forHome: true, by: Int.max)
board.adjustSets(forHome: true, by: 1)
precondition(board.homeSets == Int.max)
board.adjustFouls(forHome: false, by: Int.max)
board.adjustFouls(forHome: false, by: 1)
precondition(board.awayFouls == Int.max)

// The deadline-based clock reflects elapsed time and stops at zero.
let start = Date(timeIntervalSince1970: 1_000)
board.start(at: start)
board.updateClock(at: start.addingTimeInterval(31))
precondition(board.clockText == "09:29")
board.updateClock(at: start.addingTimeInterval(700))
board.updateClock(at: start.addingTimeInterval(701))
precondition(board.clockText == "00:00" && !board.isRunning)

board.resetClock()
board.start(at: start)
board.pause(at: start.addingTimeInterval(600))
board.pause(at: start.addingTimeInterval(601))

board.resetClock()
board.start(at: start)
board.adjustClock(by: 30, at: start.addingTimeInterval(10))
precondition(board.isRunning && board.remainingSeconds == 620)
precondition(board.endDate == start.addingTimeInterval(630))
board.adjustClock(by: -15, at: start.addingTimeInterval(10))
precondition(board.isRunning && board.remainingSeconds == 605)
precondition(board.endDate == start.addingTimeInterval(615))
board.adjustClock(by: -700, at: start.addingTimeInterval(10))
precondition(!board.isRunning && board.remainingSeconds == 0 && board.endDate == nil)
board.adjustClock(by: 5, at: start.addingTimeInterval(10))
precondition(board.remainingSeconds == 5 && !board.isRunning)
board.start(at: start.addingTimeInterval(10))
precondition(board.isRunning && board.endDate == start.addingTimeInterval(15))
board.adjustClock(by: -100, at: start.addingTimeInterval(10))
precondition(!board.isRunning && board.remainingSeconds == 0)

// Pausing preserves remaining time; resetting retains team names.
board.resetGame()
board.homeName = "TIGERS"
board.adjustScore(forHome: true, by: 2)
board.nextPeriod()
board.nextPeriod()
board.start(at: start)
board.pause(at: start.addingTimeInterval(20))
precondition(board.remainingSeconds == 580)
board.resetGame()
precondition(board.homeName == "TIGERS" && board.homeScore == 0)
precondition(board.period == 1 && board.remainingSeconds == 600 && !board.isRunning)

// Older saved games restore with defaults for fields introduced later.
let legacyData = """
{"homeName":"TIGERS","awayName":"BEARS","homeScore":12,"awayScore":9,"period":2,"duration":600,"remainingSeconds":420,"isRunning":false}
""".data(using: .utf8)!
let restored = try JSONDecoder().decode(Scoreboard.self, from: legacyData)
precondition(restored.sport == .general && restored.homeScore == 12 && restored.period == 2)
precondition(restored.homeSets == 0 && restored.awaySets == 0)
precondition(restored.homeFouls == 0 && restored.awayFouls == 0)

// Volleyball tracks sets separately from points and does not start the clock.
board.start(at: start)
board.changeSport(to: .volleyball)
precondition(!board.isRunning && board.homeName == "TIGERS" && board.homeScore == 0)
board.start(at: start)
precondition(!board.isRunning)
board.adjustSets(forHome: true, by: -1)
board.adjustSets(forHome: true, by: 1)
board.adjustSets(forHome: false, by: 2)
board.adjustScore(forHome: true, by: 25)
board.resetSetPoints()
precondition(board.homeScore == 0 && board.homeSets == 1 && board.awaySets == 2)
let roundTrip = try JSONDecoder().decode(Scoreboard.self, from: JSONEncoder().encode(board))
precondition(roundTrip == board)
board.resetGame()
precondition(board.sport == .volleyball && board.homeSets == 0 && board.awaySets == 0)

// Basketball foul counts persist and reset independently of scores.
board.changeSport(to: .basketball)
precondition(board.duration == 12 * 60 && board.remainingSeconds == 12 * 60)
board.duration = 5 * 60
board.remainingSeconds = 30
board.resetGame()
precondition(board.duration == 12 * 60 && board.remainingSeconds == 12 * 60)
board.adjustFouls(forHome: true, by: -1)
board.adjustFouls(forHome: true, by: 3)
board.adjustFouls(forHome: false, by: 2)
board.adjustFouls(forHome: true, by: -1)
board.adjustScore(forHome: true, by: 7)
board.nextPeriod()
precondition(board.homeFouls == 2 && board.awayFouls == 2)
let savedBasketball = try JSONDecoder().decode(Scoreboard.self, from: JSONEncoder().encode(board))
precondition(savedBasketball == board)
board.resetFouls()
precondition(board.homeFouls == 0 && board.awayFouls == 0 && board.homeScore == 7 && board.period == 2)
board.adjustFouls(forHome: false, by: 1)
board.resetGame()
precondition(board.homeFouls == 0 && board.awayFouls == 0)
board.adjustFouls(forHome: true, by: 1)
board.changeSport(to: .soccer)
precondition(board.homeFouls == 0 && board.awayFouls == 0)
precondition(board.duration == 45 * 60 && board.remainingSeconds == 45 * 60)

// Regulation limits, overtime navigation, and saved games remain consistent.
board.previousPeriod()
precondition(board.period == 1)
board.nextPeriod()
board.nextPeriod()
precondition(board.period == 2 && board.isOvertime && board.periodText == "OT")
precondition(board.periodHeading == "OVERTIME" && !board.canAdvancePeriod)
board.nextPeriod()
precondition(board.period == 2 && board.isOvertime)
board.previousPeriod()
precondition(board.period == 2 && !board.isOvertime && board.canAdvancePeriod)
board.previousPeriod()
precondition(board.period == 1)
board.changeSport(to: .basketball)
for _ in 0..<6 { board.nextPeriod() }
precondition(board.period == 4 && board.isOvertime && !board.canAdvancePeriod)
let savedOvertime = try JSONDecoder().decode(Scoreboard.self, from: JSONEncoder().encode(board))
precondition(savedOvertime == board && savedOvertime.periodHeading == "OVERTIME")
board.previousPeriod()
precondition(board.period == 4 && !board.isOvertime && board.canAdvancePeriod)
board.previousPeriod()
precondition(board.period == 3)
board.nextPeriod()
board.nextPeriod()
board.resetGame()
precondition(board.period == 1 && !board.isOvertime)
let oldBasketball = """
{"sport":"basketball","period":9,"homeScore":12}
""".data(using: .utf8)!
let restoredBasketball = try JSONDecoder().decode(Scoreboard.self, from: oldBasketball)
precondition(restoredBasketball.period == 4 && !restoredBasketball.isOvertime && restoredBasketball.homeScore == 12)
precondition(restoredBasketball.duration == 12 * 60 && restoredBasketball.remainingSeconds == 12 * 60)
let oldSoccer = """
{"sport":"soccer","period":8}
""".data(using: .utf8)!
let restoredSoccer = try JSONDecoder().decode(Scoreboard.self, from: oldSoccer)
precondition(restoredSoccer.period == 2 && !restoredSoccer.isOvertime)
precondition(restoredSoccer.duration == 45 * 60 && restoredSoccer.remainingSeconds == 45 * 60)
board.changeSport(to: .general)
precondition(board.duration == 10 * 60 && board.remainingSeconds == 10 * 60)
for _ in 0..<6 { board.nextPeriod() }
precondition(board.period == 7 && !board.isOvertime && board.periodHeading == "PERIOD 7")

let suiteName = "ScoreboardChecks.\(UUID().uuidString)"
let defaults = UserDefaults(suiteName: suiteName)!
let sharedStore = ScoreboardStore(defaults: defaults)
let firstWindow = sharedStore
let secondWindow = sharedStore
var firstObservedBoard = Scoreboard()
var secondObservedBoard = Scoreboard()
let firstSubscription = firstWindow.$board.sink { firstObservedBoard = $0 }
let secondSubscription = secondWindow.$board.sink { secondObservedBoard = $0 }
firstWindow.board.adjustScore(forHome: true, by: 1)
secondWindow.board.adjustScore(forHome: false, by: 2)
precondition(firstWindow.board.homeScore == 1 && firstWindow.board.awayScore == 2)
precondition(firstObservedBoard == sharedStore.board && secondObservedBoard == sharedStore.board)
let reloadedStore = ScoreboardStore(defaults: defaults)
precondition(reloadedStore.board == sharedStore.board)
sharedStore.board.start(at: start)
let expiredStore = ScoreboardStore(defaults: defaults, now: start.addingTimeInterval(700))
precondition(expiredStore.board.remainingSeconds == 0 && !expiredStore.board.isRunning)
let persistedExpiredStore = ScoreboardStore(defaults: defaults, now: start.addingTimeInterval(700))
precondition(persistedExpiredStore.board == expiredStore.board)
firstSubscription.cancel()
secondSubscription.cancel()
defaults.removePersistentDomain(forName: suiteName)

print("Scoreboard checks passed")
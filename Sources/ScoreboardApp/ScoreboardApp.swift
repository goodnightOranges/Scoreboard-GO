import SwiftUI
import Combine
import AVFoundation
import ScoreboardCore
#if os(iOS)
import UIKit
#endif

/// Native SwiftUI entry point for the scoreboard application.
@main
struct ScoreboardApp: App {
    /// Persisted shared game state supplied to every window.
    @StateObject private var store = ScoreboardStore()

    /// Builds the primary application window and platform-specific sizing.
    var body: some Scene {
        WindowGroup {
            ScoreboardView(store: store)
        }
        #if os(macOS)
        .defaultSize(width: 940, height: 720)
        #endif
    }
}

/// Plays the bundled buzzer sound on a dedicated serial queue.
private final class BuzzerSoundPlayer {
    private let queue = DispatchQueue(label: "scoreboard.buzzer", qos: .userInitiated)
    private var player: AVAudioPlayer?

    /// Loads the buzzer resource and prepares it for playback.
    init() {
        #if SWIFT_PACKAGE
        let soundURL = Bundle.module.url(forResource: "buzzer", withExtension: "wav")
        #else
        let soundURL = Bundle.main.url(forResource: "buzzer", withExtension: "wav")
        #endif
        if let soundURL {
            queue.async { [self] in
                player = try? AVAudioPlayer(contentsOf: soundURL)
                player?.prepareToPlay()
            }
        }
    }

    /// Starts playback from the beginning.
    func play() {
        queue.async { [self] in
            player?.currentTime = 0
            player?.play()
        }
    }
}

/// Presents and persists a single scoreboard.
struct ScoreboardView: View {
    @ObservedObject private var store: ScoreboardStore
    @Binding private var board: Scoreboard
    @State private var showingSettings = false
    @State private var confirmingReset = false
    @State private var confirmingPointsReset = false
    @State private var confirmingFoulsReset = false
    @State private var contentHeight: CGFloat = 0
    @State private var buzzer = BuzzerSoundPlayer()
    @AppStorage("scoreboard.soundsEnabled") private var soundsEnabled = true
    private let ticker = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()

    private let ink = Color(red: 0.92, green: 0.93, blue: 0.90)
    private let muted = Color(red: 0.69, green: 0.72, blue: 0.69)
    private let accent = Color(red: 0.39, green: 0.91, blue: 0.49)
    private let awayColor = Color(red: 0.42, green: 0.76, blue: 0.80)
    private let destructive = Color(red: 0.94, green: 0.36, blue: 0.34)
    private let paper = Color(red: 0.025, green: 0.03, blue: 0.03)
    private let panel = Color(red: 0.065, green: 0.075, blue: 0.075)
    private let displayPanel = Color(red: 0.012, green: 0.016, blue: 0.016)
    private let buttonFill = Color(red: 0.12, green: 0.14, blue: 0.135)
    private let adjustmentButtonFill = Color(red: 0.28, green: 0.31, blue: 0.30)
    private let inactiveAdjustmentButtonFill = Color(red: 0.22, green: 0.24, blue: 0.23)

    /// Creates the view and binds it to the shared scoreboard store.
    init(store: ScoreboardStore) {
        _store = ObservedObject(wrappedValue: store)
        _board = Binding(get: { store.board }, set: { store.board = $0 })
    }

    /// Builds the adaptive portrait or landscape scoreboard interface.
    var body: some View {
        GeometryReader { geometry in
            scoreboardContent(size: geometry.size)
                .fixedSize(horizontal: false, vertical: true)
                .background(GeometryReader { content in
                    Color.clear.preference(key: ScoreboardHeightKey.self, value: content.size.height)
                })
                .scaleEffect(contentHeight > 0 ? min(1, geometry.size.height / contentHeight) : 1, anchor: .top)
                .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
                .onPreferenceChange(ScoreboardHeightKey.self) { contentHeight = $0 }
                .background(paper.ignoresSafeArea())
        }
        .foregroundStyle(ink)
        .preferredColorScheme(.dark)
        .tint(accent)
        .onReceive(ticker) { now in
            let wasRunning = board.isRunning
            board.updateClock(at: now)
            if soundsEnabled && wasRunning && !board.isRunning && board.remainingSeconds == 0 {
                buzzer.play()
            }
        }
        .sheet(isPresented: $showingSettings) {
            SettingsView(board: $board)
        }
        .alert("Reset the game?", isPresented: $confirmingReset) {
            Button("Reset game", role: .destructive) { board.resetGame() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(resetGameMessage)
        }
        .alert("Reset set points?", isPresented: $confirmingPointsReset) {
            Button("Reset points", role: .destructive) { board.resetSetPoints() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The current points will be reset. Sets won will stay the same.")
        }
        .alert("Reset team fouls?", isPresented: $confirmingFoulsReset) {
            Button("Reset fouls", role: .destructive) { board.resetFouls() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Both teams' fouls will be reset. Scores and the clock will stay the same.")
        }
    }

    private var resetGameMessage: String {
        switch board.sport {
        case .basketball:
            return "Scores, team fouls, quarter, and game clock will be reset."
        case .soccer:
            return "Scores, half, and game clock will be reset."
        case .volleyball:
            return "Points and sets won will be reset."
        case .general:
            return "Scores, period, and game clock will be reset."
        }
    }

    @ViewBuilder
    private func scoreboardContent(size: CGSize) -> some View {
        if size.width > size.height {
            landscapeScoreboard(size: size)
        } else {
            portraitScoreboard(size: size)
        }
    }

    private func portraitScoreboard(size: CGSize) -> some View {
        let compactPhone = size.width < 600
        return VStack(spacing: 0) {
            header
            VStack(spacing: compactPhone ? 14 : 24) {
                gameHeader
                scoreArea(
                    compact: compactPhone,
                    scoreHeight: compactPhone ? max(112, min(164, size.height * 0.22)) : 100
                )
                if board.sport.hasClock {
                    clockArea(
                        compact: compactPhone,
                        displayHeight: compactPhone ? max(72, min(96, size.height * 0.12)) : 62
                    )
                } else {
                    setsArea(compact: compactPhone)
                }
                if board.sport == .basketball {
                    foulsArea(compact: compactPhone)
                }
                footer
            }
            .frame(maxWidth: 760)
            .padding(.horizontal, 22)
            .padding(.top, compactPhone ? 20 : 30)
            .padding(.bottom, compactPhone ? 20 : 32)
            .frame(maxWidth: .infinity)
        }
        .frame(minHeight: size.height, alignment: .top)
    }

    private func landscapeScoreboard(size: CGSize) -> some View {
        let scoreHeight = max(60, min(120, size.height * 0.24))
        let centerWidth = max(185, min(280, size.width * 0.31))
        return VStack(spacing: 0) {
            header
            HStack(alignment: .top, spacing: 8) {
                landscapeTeam(isHome: true, scoreHeight: scoreHeight)
                VStack(spacing: 8) {
                    Text(board.sport.name.uppercased())
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(accent)
                        .lineLimit(1)
                    if board.sport.hasClock {
                        clockArea(compact: true, displayHeight: max(40, min(62, size.height * 0.14)), landscape: true)
                        periodControls(compact: true)
                    }
                    Spacer(minLength: 0)
                    HStack(spacing: 32) {
                        if board.sport == .basketball {
                            landscapeResetButton("Reset fouls", caption: "FOULS") { confirmingFoulsReset = true }
                        } else if board.sport == .volleyball {
                            landscapeResetButton("Reset current set points", caption: "POINTS") { confirmingPointsReset = true }
                        }
                        landscapeResetButton("Reset game", caption: "GAME", destructive: true) { confirmingReset = true }
                    }
                }
                .frame(
                    width: centerWidth,
                    height: max(44, size.height - 80)
                )
                landscapeTeam(isHome: false, scoreHeight: scoreHeight)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: 1100)
            .frame(maxWidth: .infinity)
        }
        .frame(minHeight: size.height, alignment: .top)
    }

    private func landscapeTeam(isHome: Bool, scoreHeight: CGFloat) -> some View {
        let name = isHome ? "HOME" : "AWAY"
        return VStack(spacing: 8) {
            teamColumn(name: name, score: isHome ? board.homeScore : board.awayScore, isHome: isHome, compact: true, scoreHeight: scoreHeight)
            if board.sport == .basketball {
                foulControls(name: name, count: isHome ? board.homeFouls : board.awayFouls, isHome: isHome, compact: true, heading: "FOULS")
            } else if board.sport == .volleyball {
                setControls(name: name, count: isHome ? board.homeSets : board.awaySets, isHome: isHome, compact: true, heading: "SETS WON")
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func landscapeResetButton(_ label: String, caption: String, destructive: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: "arrow.counterclockwise")
                Text(caption).font(.system(size: 9, weight: .bold))
            }
                .frame(width: 44, height: 44)
                .background(buttonFill, in: RoundedRectangle(cornerRadius: 6))
                .foregroundStyle(destructive ? self.destructive : muted)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .help(label)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "square.grid.3x3.fill")
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(accent)
            Text("SCOREBOARD - GO")
                .font(.system(size: 14, weight: .black, design: .rounded))
                .tracking(1.5)
            Spacer()
            Button { showingSettings = true } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 40, height: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("SETTINGS")
            .accessibilityLabel("SETTINGS")
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .background(displayPanel)
        .overlay(alignment: .bottom) { Rectangle().fill(ink.opacity(0.14)).frame(height: 1) }
    }

    private var gameHeader: some View {
        HStack {
            Text(board.sport.name.uppercased())
                .font(.system(size: 16, weight: .bold))
                .tracking(1.5)
                .foregroundStyle(accent)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer()
            if board.sport.hasClock {
                HStack(spacing: 6) {
                    Circle().fill(board.isRunning ? accent : muted).frame(width: 7, height: 7)
                    Text(board.isRunning ? "CLOCK RUNNING" : "CLOCK STOPPED")
                        .font(.system(size: 12, weight: .bold))
                        .tracking(0.7)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .foregroundStyle(muted)
            }
        }
    }

    /// Displays both team scores with spacing and digit height suited to the layout.
    private func scoreArea(compact: Bool, scoreHeight: CGFloat = 100) -> some View {
        HStack(spacing: compact ? 8 : 18) {
            teamColumn(name: "HOME", score: board.homeScore, isHome: true, compact: compact, scoreHeight: scoreHeight)
            VStack(spacing: 8) {
                Rectangle().fill(ink.opacity(0.22)).frame(width: 1, height: 32)
                Text("VS").font(.system(size: 12, weight: .black)).foregroundStyle(muted)
                Rectangle().fill(ink.opacity(0.22)).frame(width: 1, height: 32)
            }
            teamColumn(name: "AWAY", score: board.awayScore, isHome: false, compact: compact, scoreHeight: scoreHeight)
        }
    }

    /// Displays one team's name, score, and score adjustment controls.
    private func teamColumn(name: String, score: Int, isHome: Bool, compact: Bool, scoreHeight: CGFloat) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                Circle().fill(isHome ? accent : awayColor).frame(width: 8, height: 8)
                Text(name.isEmpty ? (isHome ? "HOME" : "GUEST") : name.uppercased())
                    .lineLimit(1)
                        .minimumScaleFactor(0.8)
            }
                    .font(.system(size: 16, weight: .heavy))
            .tracking(1)
            .padding(.top, compact ? 8 : 22)
            DigitalDisplay(value: "\(score)", color: accent)
                .frame(maxWidth: .infinity)
                .frame(height: scoreHeight)
                .padding(.top, compact ? 8 : 10)
                .padding(.bottom, compact ? 3 : 5)
                .accessibilityLabel("\(name) score: \(score)")
                .padding(.bottom, compact ? 6 : 8)
            HStack(spacing: 12) {
                scoreButton("minus", label: "Subtract one from \(name)", disabled: score == 0, compact: compact) { board.adjustScore(forHome: isHome, by: -1) }
                scoreButton("plus", label: "Add one to \(name)", prominent: true, compact: compact) { board.adjustScore(forHome: isHome, by: 1) }
            }
            .padding(.horizontal, compact ? 8 : 14)
            .padding(.bottom, compact ? 8 : 18)
        }
        .frame(maxWidth: .infinity)
        .background(panel, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(ink.opacity(0.20)))
    }

    /// Builds an accessible score adjustment button with the shared scoreboard styling.
    private func scoreButton(_ symbol: String, label: String, prominent: Bool = false, disabled: Bool = false, compact: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .bold))
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .background(prominent ? accent : (disabled ? inactiveAdjustmentButtonFill : adjustmentButtonFill), in: RoundedRectangle(cornerRadius: 6))
                .foregroundStyle(prominent ? displayPanel : ink)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .accessibilityLabel(label)
        .help(label)
    }

    /// Displays the game clock and its start, pause, and reset controls.
    private func clockArea(compact: Bool = false, displayHeight: CGFloat = 62, landscape: Bool = false) -> some View {
        VStack(spacing: compact ? 10 : 18) {
            if landscape {
                Text("GAME CLOCK")
                    .font(.system(size: 12, weight: .heavy))
                    .tracking(1.2)
                    .foregroundStyle(muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            } else {
                HStack {
                    Text("GAME CLOCK")
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    Spacer()
                    Text(board.periodHeading)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .font(.system(size: 12, weight: .heavy))
                .tracking(1.2)
                .foregroundStyle(muted)
            }

            DigitalDisplay(value: board.clockText, color: accent)
                .frame(height: displayHeight)
                .accessibilityLabel("Game clock: \(board.clockText)")

            HStack(spacing: 12) {
                Button { board.resetClock() } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .frame(width: 48, height: 44)
                        .background(adjustmentButtonFill, in: RoundedRectangle(cornerRadius: 6))
                }
                .help("RESET CLOCK")
                .accessibilityLabel("RESET CLOCK")
                Button {
                    if board.isRunning {
                        board.pause()
                    } else {
                        board.start()
                    }
                } label: {
                    Group {
                        if landscape {
                            Image(systemName: board.isRunning ? "pause.fill" : "play.fill")
                        } else {
                            Label(board.isRunning ? "PAUSE CLOCK" : "START CLOCK", systemImage: board.isRunning ? "pause.fill" : "play.fill")
                        }
                    }
                        .font(.system(size: 14, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(
                            (!board.isRunning && board.remainingSeconds == 0)
                                ? inactiveAdjustmentButtonFill
                                : adjustmentButtonFill,
                            in: RoundedRectangle(cornerRadius: 6)
                        )
                }
                .disabled(!board.isRunning && board.remainingSeconds == 0)
                .buttonStyle(ScoreboardButtonStyle())
                .accessibilityLabel(board.isRunning ? "Pause clock" : "Start clock")
                .help(board.isRunning ? "Pause clock" : "Start clock")
            }
            .buttonStyle(.plain)
            .foregroundStyle(ink)
        }
        .padding(compact ? 12 : 22)
        .background(displayPanel, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(ink.opacity(0.20)))
    }

    /// Displays basketball team foul counters and their shared reset control.
    private func foulsArea(compact: Bool = false) -> some View {
        VStack(spacing: compact ? 4 : 16) {
            HStack {
                Text("FOULS")
                Spacer()
                Button { confirmingFoulsReset = true } label: {
                    Label("RESET FOULS", systemImage: "arrow.counterclockwise")
                        .padding(.horizontal, 8)
                        .frame(height: 32)
                        .background(buttonFill, in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                }
                .help("RESET FOULS")
                .accessibilityLabel("RESET FOULS")
            }
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(muted)
            .padding(.bottom, compact ? 6 : 8)

            HStack(spacing: 16) {
                foulControls(name: "HOME", count: board.homeFouls, isHome: true, compact: compact)
                foulControls(name: "AWAY", count: board.awayFouls, isHome: false, compact: compact)
            }
        }
        .buttonStyle(.plain)
        .padding(compact ? 8 : 18)
        .background(panel, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(ink.opacity(0.14)))
    }

    /// Displays and adjusts the selected team's foul count.
    private func foulControls(name: String, count: Int, isHome: Bool, compact: Bool, heading: String? = nil) -> some View {
        VStack(spacing: compact ? 2 : 8) {
            Text(heading ?? name.uppercased())
                .font(.system(size: 13, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(muted)
            HStack(spacing: 8) {
                Button { board.adjustFouls(forHome: isHome, by: -1) } label: {
                    Image(systemName: "minus")
                        .frame(width: 44, height: 44)
                        .background(count == 0 ? inactiveAdjustmentButtonFill : adjustmentButtonFill, in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                }
                .disabled(count == 0)
                .buttonStyle(ScoreboardButtonStyle())
                .accessibilityLabel("Subtract foul from \(name)")
                .help("Subtract foul from \(name)")
                DigitalDisplay(value: "\(count)", color: accent)
                    .frame(maxWidth: 48)
                    .frame(height: compact ? 24 : 32)
                    .accessibilityLabel("\(name) team fouls: \(count)")
                Button { board.adjustFouls(forHome: isHome, by: 1) } label: {
                    Image(systemName: "plus")
                        .frame(width: 44, height: 44)
                        .background(adjustmentButtonFill, in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Add foul to \(name)")
                .help("Add foul to \(name)")
            }
        }
        .frame(maxWidth: .infinity)
    }

    /// Displays volleyball sets won and the current set's points reset control.
    private func setsArea(compact: Bool = false) -> some View {
        VStack(spacing: compact ? 8 : 18) {
            HStack {
                Text("SETS WON")
                Spacer()
            }
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(muted)

            HStack(spacing: 16) {
                setControls(name: "HOME", count: board.homeSets, isHome: true, compact: compact)
                setControls(name: "AWAY", count: board.awaySets, isHome: false, compact: compact)
            }
        }
        .buttonStyle(.plain)
        .padding(compact ? 10 : 22)
        .background(displayPanel, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(ink.opacity(0.20)))
    }

    /// Displays and adjusts the selected team's sets won.
    private func setControls(name: String, count: Int, isHome: Bool, compact: Bool, heading: String? = nil) -> some View {
        VStack(spacing: compact ? 6 : 10) {
            Text(heading ?? name.uppercased())
                .font(.system(size: 13, weight: .bold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(muted)
            HStack(spacing: compact ? 12 : 16) {
                Button { board.adjustSets(forHome: isHome, by: -1) } label: {
                    Image(systemName: "minus")
                        .frame(width: 44, height: 44)
                        .background(count == 0 ? inactiveAdjustmentButtonFill : adjustmentButtonFill, in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                }
                .disabled(count == 0)
                .buttonStyle(ScoreboardButtonStyle())
                .accessibilityLabel("Subtract set from \(name)")
                DigitalDisplay(value: "\(count)", color: accent)
                    .frame(maxWidth: 48)
                    .frame(height: compact ? 24 : 32)
                    .accessibilityLabel("\(name) sets won: \(count)")
                Button { board.adjustSets(forHome: isHome, by: 1) } label: {
                    Image(systemName: "plus")
                        .frame(width: 44, height: 44)
                        .background(adjustmentButtonFill, in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Add set to \(name)")
            }
            .foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity)
    }

    private var footer: some View {
        HStack {
            if board.sport.hasClock {
                periodControls()
            } else {
                resetPointsButton
            }
            Spacer(minLength: 8)
            resetGameButton
        }
    }

    private func periodControls(compact: Bool = false) -> some View {
        VStack(spacing: 4) {
            if compact {
                Text(board.sport.periodName.uppercased())
                    .font(.system(size: 12, weight: .heavy))
                    .tracking(1)
                    .foregroundStyle(muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            HStack(spacing: compact ? 4 : 8) {
                if !compact {
                    Text(board.sport.periodName.uppercased())
                        .font(.system(size: 12, weight: .heavy))
                        .tracking(1)
                        .foregroundStyle(muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(width: 68, alignment: .leading)
                    }
                Button { board.previousPeriod() } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 16, weight: .bold))
                        .frame(width: 44, height: 44)
                        .background(board.period <= 1 ? inactiveAdjustmentButtonFill : adjustmentButtonFill, in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                }
                .disabled(board.period <= 1)
                .buttonStyle(ScoreboardButtonStyle())
                .accessibilityLabel("Previous \(board.sport.periodName.lowercased())")
                Text(board.periodText)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .frame(width: 28)
                Button { board.nextPeriod() } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .bold))
                        .frame(width: 44, height: 44)
                        .background(!board.canAdvancePeriod ? inactiveAdjustmentButtonFill : adjustmentButtonFill, in: RoundedRectangle(cornerRadius: 6))
                        .contentShape(Rectangle())
                }
                .disabled(!board.canAdvancePeriod)
                .buttonStyle(ScoreboardButtonStyle())
                .accessibilityLabel("Next \(board.sport.periodName.lowercased())")
            }
            .buttonStyle(.plain)
        }
    }

    private var resetPointsButton: some View {
        Button { confirmingPointsReset = true } label: {
            Label("RESET POINTS", systemImage: "arrow.counterclockwise")
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 12)
                .frame(height: 44)
                .background(buttonFill, in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(muted)
        .accessibilityLabel("Reset current set points")
    }

    private var resetGameButton: some View {
        Button(role: .destructive) { confirmingReset = true } label: {
            Label("RESET GAME", systemImage: "arrow.counterclockwise")
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 12)
                .frame(height: 44)
                .background(buttonFill, in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(destructive)
    }
}

/// Tracks the natural rendered height of the scoreboard content.
private struct ScoreboardHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    /// Keeps the tallest content height reported during layout.
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

/// Applies enabled, pressed, and disabled visual states to scoreboard buttons.
private struct ScoreboardButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(isEnabled ? (configuration.isPressed ? 0.84 : 1) : 0.78)
    }
}

/// Renders numeric text as scalable seven-segment scoreboard digits.
struct DigitalDisplay: View {
    let value: String
    let color: Color

    private let digitWidth: CGFloat = 48
    private let digitHeight: CGFloat = 88
    private let gap: CGFloat = 8

    var body: some View {
        let characters = Array(value)
        let width = characters.reduce(CGFloat.zero) { total, character in
            total + (character == ":" ? 16 : digitWidth)
        } + gap * CGFloat(max(0, characters.count - 1))

        Canvas { context, size in
            let scale = min(size.width / max(width, 1), size.height / digitHeight)
            let originX = (size.width - width * scale) / 2
            let originY = (size.height - digitHeight * scale) / 2
            context.translateBy(x: originX, y: originY)
            context.scaleBy(x: scale, y: scale)

            // Draw inactive segments faintly so each digit resembles a physical display.
            var offset: CGFloat = 0
            for character in characters {
                if character == ":" {
                    context.fill(Path(roundedRect: CGRect(x: offset + 4, y: 24, width: 8, height: 8), cornerRadius: 2), with: .color(color))
                    context.fill(Path(roundedRect: CGRect(x: offset + 4, y: 56, width: 8, height: 8), cornerRadius: 2), with: .color(color))
                    offset += 16 + gap
                    continue
                }

                let active = segments(for: character)
                for index in 0..<7 {
                    var path = segment(index)
                    path = path.applying(CGAffineTransform(translationX: offset, y: 0))
                    context.fill(path, with: .color(color.opacity(active.contains(index) ? 1 : 0.08)))
                }
                offset += digitWidth + gap
            }
        }
        .aspectRatio(width / digitHeight, contentMode: .fit)
        .accessibilityElement(children: .ignore)
    }

    /// Returns the active segment indices for a digit; unsupported characters are blank.
    private func segments(for character: Character) -> Set<Int> {
        switch character {
        case "0": return [0, 1, 2, 4, 5, 6]
        case "1": return [2, 5]
        case "2": return [0, 2, 3, 4, 6]
        case "3": return [0, 2, 3, 5, 6]
        case "4": return [1, 2, 3, 5]
        case "5": return [0, 1, 3, 5, 6]
        case "6": return [0, 1, 3, 4, 5, 6]
        case "7": return [0, 2, 5]
        case "8": return [0, 1, 2, 3, 4, 5, 6]
        case "9": return [0, 1, 2, 3, 5, 6]
        default: return []
        }
    }

    /// Builds one segment in a fixed coordinate space before the canvas scales it.
    private func segment(_ index: Int) -> Path {
        let horizontal: [(CGFloat, CGFloat)] = [(8, 0), (40, 0), (44, 4), (40, 8), (8, 8), (4, 4)]
        let vertical: [(CGFloat, CGFloat)] = [(0, 8), (4, 4), (8, 8), (8, 36), (4, 40), (0, 36)]
        let points: [(CGFloat, CGFloat)]
        let offset: CGPoint
        // Indices run top, upper left, upper right, middle, lower left, lower right, bottom.
        switch index {
        case 0: points = horizontal; offset = .zero
        case 1: points = vertical; offset = .zero
        case 2: points = vertical; offset = CGPoint(x: 40, y: 0)
        case 3: points = horizontal; offset = CGPoint(x: 0, y: 40)
        case 4: points = vertical; offset = CGPoint(x: 0, y: 44)
        case 5: points = vertical; offset = CGPoint(x: 40, y: 44)
        default: points = horizontal; offset = CGPoint(x: 0, y: 80)
        }
        var path = Path()
        path.move(to: CGPoint(x: points[0].0 + offset.x, y: points[0].1 + offset.y))
        for point in points.dropFirst() {
            path.addLine(to: CGPoint(x: point.0 + offset.x, y: point.1 + offset.y))
        }
        path.closeSubpath()
        return path
    }
}

/// Edits game settings in a draft before applying confirmed changes to the scoreboard.
struct SettingsView: View {
    @Binding var board: Scoreboard
    @Environment(\.dismiss) private var dismiss
    @AppStorage("scoreboard.soundsEnabled") private var soundsEnabled = true
    @State private var minutes = 10
    @State private var seconds = 0
    @State private var sport: Sport = .general
    @State private var confirmingSportChange = false

    private var sportSelection: Binding<Sport> {
        Binding(
            get: { sport },
            set: { selectedSport in
                sport = selectedSport
                guard let duration = selectedSport.defaultClockDuration else { return }
                minutes = duration / 60
                seconds = duration % 60
            }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Sport") {
                    Picker("Sport", selection: sportSelection) {
                        ForEach(Sport.allCases) { sport in
                            Text(sport.name).tag(sport)
                        }
                    }
                }
                Section("Sound") {
                    Toggle("Buzzer", isOn: $soundsEnabled)
                }
                if sport.hasClock {
                    Section("Game clock") {
                        Stepper("Minutes: \(minutes)", value: $minutes, in: 0...99)
                        Stepper("Seconds: \(seconds)", value: $seconds, in: 0...59)
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        if sport != board.sport {
                            confirmingSportChange = true
                        } else {
                            saveSettings()
                        }
                    }
                    .disabled(sport.hasClock && minutes == 0 && seconds == 0)
                }
            }
            .onAppear {
                minutes = board.duration / 60
                seconds = board.duration % 60
                sport = board.sport
            }
            .alert("Change sport?", isPresented: $confirmingSportChange) {
                Button("Change sport", role: .destructive) { saveSettings() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Changing sports resets the scores, sets, fouls, period, and clock.")
            }
        }
        .frame(minWidth: 300, minHeight: 300)
    }

    /// Applies sport and clock settings, resetting the clock if its duration changed.
    private func saveSettings() {
        board.changeSport(to: sport)
        let configuredDuration = minutes * 60 + seconds
        if sport.hasClock && board.duration != configuredDuration {
            board.duration = configuredDuration
            board.resetClock()
        }
        dismiss()
    }
}
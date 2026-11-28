# Scoreboard - GO

A native SwiftUI scoreboard for macOS 13 and later and iOS 16 and later. Adjust either team's score, change the period, and start, pause, or reset the game clock. Settings let you choose a sport and edit the clock duration to the second. Team labels are currently HOME and AWAY. The current game is saved on the device, and a running clock accounts for time spent in the background.

Choose General, Basketball, Soccer, or Volleyball in game settings. Timed modes default to a 10-minute period for General, a 12-minute quarter for Basketball, and a 45-minute half for Soccer; these durations remain editable. Timed modes use an adjustable countdown clock and manual period, quarter, or half controls; the app does not enforce sport-specific timing or scoring rules. Basketball tracks team fouls independently; reset them manually when needed, since changing the quarter does not reset them. Volleyball has no game clock: adjust points and sets won independently, and reset points between sets. Switching sports asks for confirmation and resets the current game while keeping team names. Existing saved games open in General mode.

Basketball has four quarters and soccer has two halves. Press the period plus button once after regulation to select a single overtime period (OT); use minus to return to the last regulation period. The clock is not reset automatically when changing periods. General mode has no fixed period limit.

## Run

Open `Scoreboard.xcodeproj` in Xcode, select the Scoreboard scheme and a Mac or iPhone simulator, and run. To install on a physical iPhone, select your development team under Signing & Capabilities and use a unique bundle identifier.

With Swift and the macOS SDK installed, the Mac version can also be run from the project directory with `swift run ScoreboardApp`.

## Check the game logic

Run `swift run ScoreboardChecks` to check score boundaries, integer overflow handling, clock behavior, saved-game compatibility, sport switching, volleyball sets, basketball fouls, and game reset without an external test framework.
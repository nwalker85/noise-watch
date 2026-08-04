import ArgumentParser
import Foundation
import NoiseWatchCore

@main
struct NoiseWatch: ParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "noise-watch",
        abstract: "Who just made noise on this Mac.",
        discussion: """
        Default (no flags): one snapshot of recent audio output and notification \
        senders, then exit.
        """,
        version: noiseWatchVersion
    )

    @Flag(name: .customLong("watch"), help: "Live table until Ctrl-C.")
    var watch = false

    @Flag(help: "Include idle CoreAudio clients.")
    var all = false

    @Flag(help: "Emit JSON lines instead of the table.")
    var json = false

    @Flag(inversion: .prefixedNo, help: "Include recent notification senders.")
    var notifications = true

    @Flag(name: .customLong("log-hints"), help: "Include recent notification/system-sound log lines.")
    var logHints = false

    @Option(name: .customLong("interval"), help: "Poll interval for --watch (seconds).")
    var interval: Double = 0.25

    @Option(name: .customLong("active-window"), help: "Keep recently noisy apps visible (seconds).")
    var activeWindow: Double = 30

    mutating func validate() throws {
        guard interval > 0 else {
            throw ValidationError("--interval must be > 0")
        }
        guard activeWindow > 0 else {
            throw ValidationError("--active-window must be > 0")
        }
    }

    func run() throws {
        let options = RunOptions(
            interval: interval,
            activeWindow: activeWindow,
            once: !watch,
            all: all,
            json: json,
            logHints: logHints,
            notifications: notifications
        )
        do {
            try NoiseWatchRunner.run(options)
        } catch {
            FileHandle.standardError.write(Data("noise-watch: \(error)\n".utf8))
            throw ExitCode.failure
        }
    }
}

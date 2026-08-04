import Foundation

public struct RunOptions: Sendable {
    public var interval: TimeInterval
    public var activeWindow: TimeInterval
    public var once: Bool
    public var all: Bool
    public var json: Bool
    public var logHints: Bool
    public var notifications: Bool

    public init(
        interval: TimeInterval = 0.25,
        activeWindow: TimeInterval = 30,
        once: Bool = true,
        all: Bool = false,
        json: Bool = false,
        logHints: Bool = false,
        notifications: Bool = true
    ) {
        self.interval = interval
        self.activeWindow = activeWindow
        self.once = once
        self.all = all
        self.json = json
        self.logHints = logHints
        self.notifications = notifications
    }
}

public enum NoiseWatchRunner {
    public static func run(_ options: RunOptions) throws {
        var seen: [pid_t: SeenClient] = [:]
        let notificationHistory = options.notifications && !options.json ? NotificationHistory() : nil
        let logWatcher: LogWatcher?
        if options.logHints && !options.json {
            let watcher = LogWatcher()
            try watcher.start()
            logWatcher = watcher
        } else {
            logWatcher = nil
        }
        defer { logWatcher?.stop() }

        repeat {
            let now = Date()
            let clients = try CoreAudioClients.snapshot()
            for client in clients {
                var entry = seen[client.pid] ?? SeenClient(
                    client: client,
                    firstSeen: now,
                    lastSeen: now
                )
                if client.isOutput && !entry.previousOutput {
                    entry.outputTransitions += 1
                    entry.lastOutput = now
                } else if client.isOutput {
                    entry.lastOutput = now
                }
                entry.client = client
                entry.lastSeen = now
                entry.previousOutput = client.isOutput
                seen[client.pid] = entry
            }

            if options.json {
                for entry in seen.values where entry.client.isOutput || options.all {
                    if let line = Format.jsonLine(entry) {
                        print(line)
                    }
                }
                fflush(stdout)
            } else {
                Format.printTable(
                    seen,
                    options: options,
                    notificationHistory: notificationHistory,
                    logWatcher: logWatcher
                )
            }

            if options.once { break }
            Thread.sleep(forTimeInterval: options.interval)
        } while true
    }
}

public enum Format {
    private static let jsonEncoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    private struct AudioEvent: Encodable {
        let timestamp: Date
        let pid: Int
        let app: String
        let executable: String
        let bundleID: String
        let isRunning: Bool
        let isInput: Bool
        let isOutput: Bool
        let outputTransitions: Int

        enum CodingKeys: String, CodingKey {
            case timestamp
            case pid
            case app
            case executable
            case bundleID = "bundle_id"
            case isRunning = "is_running"
            case isInput = "is_input"
            case isOutput = "is_output"
            case outputTransitions = "output_transitions"
        }
    }

    public static func jsonLine(_ entry: SeenClient) -> String? {
        let payload = AudioEvent(
            timestamp: Date(),
            pid: Int(entry.client.pid),
            app: entry.client.appName,
            executable: entry.client.executable,
            bundleID: entry.client.bundleID,
            isRunning: entry.client.isRunning,
            isInput: entry.client.isInput,
            isOutput: entry.client.isOutput,
            outputTransitions: entry.outputTransitions
        )
        guard let data = try? jsonEncoder.encode(payload) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func printTable(
        _ seen: [pid_t: SeenClient],
        options: RunOptions,
        notificationHistory: NotificationHistory?,
        logWatcher: LogWatcher?
    ) {
        let now = Date()
        let rows = seen.values
            .filter { entry in
                options.all
                    || entry.client.isOutput
                    || entry.client.isRunning
                    || entry.lastOutput.map { now.timeIntervalSince($0) <= options.activeWindow } == true
            }
            .sorted { lhs, rhs in
                let lActive = lhs.client.isOutput ? 1 : 0
                let rActive = rhs.client.isOutput ? 1 : 0
                if lActive != rActive { return lActive > rActive }
                return (lhs.lastOutput ?? lhs.lastSeen) > (rhs.lastOutput ?? rhs.lastSeen)
            }

        if !options.once {
            print("\u{001B}[2J\u{001B}[H", terminator: "")
        }
        print("noise-watch  \(DateFormatter.localizedString(from: now, dateStyle: .none, timeStyle: .medium))")
        print("CoreAudio process output. Active output is the prime suspect; recent output stays for \(Int(options.activeWindow))s.")
        print("")
        print([
            pad("PID", 6),
            pad("OUT", 5),
            pad("RUN", 7),
            pad("LAST", 8),
            pad("HITS", 5),
            pad("APP", 28),
            pad("EXEC", 18),
            "BUNDLE",
        ].joined(separator: " "))
        print(String(repeating: "─", count: 112))

        if rows.isEmpty {
            print("No active or recently active CoreAudio output clients.")
        } else {
            for entry in rows {
                let client = entry.client
                print([
                    pad(String(client.pid), 6),
                    pad(client.isOutput ? "YES" : "-", 5),
                    pad(client.isRunning ? "io" : "-", 7),
                    pad(age(entry.lastOutput, now: now), 8),
                    pad(String(entry.outputTransitions), 5),
                    pad(client.appName, 28),
                    pad(client.executable, 18),
                    clip(client.bundleID, 40),
                ].joined(separator: " "))
            }
        }

        printNotifications(notificationHistory)
        printLogHints(logWatcher)
    }

    private static func printNotifications(_ history: NotificationHistory?) {
        guard let history else { return }
        let notifications = history.recent(limit: 10)
        print("")
        print("Recent macOS notification senders")
        print(String(repeating: "─", count: 112))
        if notifications.isEmpty {
            print("No recent notification records found.")
            return
        }

        print([
            pad("WHEN", 8),
            pad("PRES", 5),
            pad("STYLE", 5),
            pad("AUTH", 5),
            pad("FLAGS", 10),
            pad("APP", 28),
            "MESSAGE",
        ].joined(separator: " "))

        let now = Date()
        for notification in notifications {
            let message = [notification.title, notification.body]
                .filter { !$0.isEmpty }
                .joined(separator: " | ")
            print([
                pad(age(notification.deliveredAt, now: now), 8),
                pad(notification.presented ? "yes" : "-", 5),
                pad(String(notification.style), 5),
                pad(notification.auth.map(String.init) ?? "-", 5),
                pad(notification.flags.map(String.init) ?? "-", 10),
                pad(notification.appName, 28),
                clip(message.isEmpty ? notification.bundleID : message, 45),
            ].joined(separator: " "))
            if !notification.bundleID.isEmpty {
                print("         \(clip(notification.bundleID, 96))")
            }
        }
    }

    private static func printLogHints(_ logWatcher: LogWatcher?) {
        guard let logWatcher else { return }
        let hints = logWatcher.recent(max: 8)
        print("")
        print("Recent notification / system-sound hints")
        print(String(repeating: "─", count: 112))
        if hints.isEmpty {
            print("Waiting for matching notification or system-sound log lines...")
            return
        }
        for line in hints {
            print(clip(line, 112))
        }
    }

    private static func age(_ date: Date?, now: Date) -> String {
        guard let date else { return "-" }
        let seconds = max(0, now.timeIntervalSince(date))
        if seconds < 1 { return "now" }
        if seconds < 60 { return String(format: "%.1fs", seconds) }
        return String(format: "%.0fm", seconds / 60)
    }

    private static func clip(_ value: String, _ width: Int) -> String {
        if value.count <= width { return value }
        guard width > 1 else { return "…" }
        return String(value.prefix(width - 1)) + "…"
    }

    private static func pad(_ value: String, _ width: Int) -> String {
        let clipped = clip(value, width)
        let missing = max(0, width - clipped.count)
        return clipped + String(repeating: " ", count: missing)
    }
}

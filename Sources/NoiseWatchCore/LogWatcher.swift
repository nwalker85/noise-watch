import Foundation

public final class LogWatcher: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []
    private var pending = ""
    private let limit: Int
    private var process: Process?

    public init(limit: Int = 40) {
        self.limit = limit
    }

    public func start() throws {
        let predicate = """
        (process == "audio.systemsoundserverd") OR \
        (process == "usernoted") OR \
        (process == "NotificationCenter") OR \
        (process == "UserNotificationCenter") OR \
        (process == "SystemUIServer") OR \
        (eventMessage CONTAINS[c] "NSSound") OR \
        (eventMessage CONTAINS[c] "systemsound") OR \
        (eventMessage CONTAINS[c] "notification sound") OR \
        (eventMessage CONTAINS[c] "PlayAlertSound")
        """

        let child = Process()
        child.executableURL = URL(fileURLWithPath: "/usr/bin/log")
        child.arguments = [
            "stream",
            "--style", "compact",
            "--predicate", predicate,
        ]

        let pipe = Pipe()
        child.standardOutput = pipe
        child.standardError = pipe
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else { return }
            self?.append(text)
        }

        try child.run()
        process = child
    }

    public func recent(max count: Int) -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return Array(lines.suffix(count))
    }

    public func stop() {
        process?.terminate()
        process = nil
    }

    private func append(_ text: String) {
        lock.lock()
        defer { lock.unlock() }

        pending += text
        let parts = pending.components(separatedBy: .newlines)
        pending = parts.last ?? ""

        for raw in parts.dropLast() {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty, !line.contains("noise-watch") else { continue }
            lines.append(line)
        }

        if lines.count > limit {
            lines.removeFirst(lines.count - limit)
        }
    }

    deinit { stop() }
}

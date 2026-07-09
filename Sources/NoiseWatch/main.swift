import AppKit
import CoreAudio
import Foundation

struct AudioClient: Hashable {
    let objectID: AudioObjectID
    let pid: pid_t
    let bundleID: String
    let appName: String
    let executable: String
    let isRunning: Bool
    let isInput: Bool
    let isOutput: Bool
}

struct SeenClient {
    var client: AudioClient
    var firstSeen: Date
    var lastSeen: Date
    var lastOutput: Date?
    var outputTransitions: Int
    var previousOutput: Bool
}

struct NotificationRecord {
    let deliveredAt: Date
    let presented: Bool
    let style: Int
    let bundleID: String
    let appName: String
    let auth: Int?
    let flags: UInt64?
    let title: String
    let body: String
    let identifier: String
}

struct NotificationPreference {
    let auth: Int?
    let flags: UInt64?
    let path: String?
}

struct Options {
    var interval: TimeInterval = 0.25
    var activeWindow: TimeInterval = 10
    var once = false
    var all = false
    var json = false
    var logHints = false
    var notifications = false
}

enum NoiseWatchError: Error, CustomStringConvertible {
    case coreAudio(String, OSStatus)

    var description: String {
        switch self {
        case let .coreAudio(action, status):
            return "\(action) failed: \(status)"
        }
    }
}

let systemObject = AudioObjectID(kAudioObjectSystemObject)
let globalScope = AudioObjectPropertyScope(kAudioObjectPropertyScopeGlobal)
let mainElement = AudioObjectPropertyElement(kAudioObjectPropertyElementMain)
var appNameCache: [String: String] = [:]
var notificationPreferenceCache: [String: NotificationPreference]?

func usage() -> Never {
    print("""
    usage: noise-watch [--once] [--all] [--json] [--notifications] [--log-hints] [--interval seconds] [--active-window seconds]

    Shows CoreAudio client processes and highlights apps with active output. Add log
    hints to catch very short notification sounds that macOS plays through system
    services instead of a long-lived app audio stream.

      --once                 print one snapshot and exit
      --all                  include idle CoreAudio clients
      --json                 emit JSON lines instead of the live table
      --notifications        show recent macOS notification senders and text
      --log-hints            include recent notification/system-sound log lines
      --interval seconds     poll interval (default: 0.25)
      --active-window secs   keep recently noisy apps visible (default: 10)
    """)
    exit(2)
}

func parseOptions() -> Options {
    var options = Options()
    var args = Array(CommandLine.arguments.dropFirst())
    while let arg = args.first {
        args.removeFirst()
        switch arg {
        case "--once":
            options.once = true
        case "--all":
            options.all = true
        case "--json":
            options.json = true
        case "--notifications":
            options.notifications = true
        case "--log-hints":
            options.logHints = true
            options.notifications = true
        case "--interval":
            guard let value = args.first, let interval = TimeInterval(value), interval > 0 else {
                usage()
            }
            args.removeFirst()
            options.interval = interval
        case "--active-window":
            guard let value = args.first, let window = TimeInterval(value), window > 0 else {
                usage()
            }
            args.removeFirst()
            options.activeWindow = window
        case "-h", "--help":
            usage()
        default:
            usage()
        }
    }
    return options
}

func propertyAddress(_ selector: AudioObjectPropertySelector,
                     scope: AudioObjectPropertyScope = globalScope) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(
        mSelector: selector,
        mScope: scope,
        mElement: mainElement
    )
}

func propertyDataSize(_ objectID: AudioObjectID,
                      _ selector: AudioObjectPropertySelector,
                      scope: AudioObjectPropertyScope = globalScope) throws -> UInt32 {
    var address = propertyAddress(selector, scope: scope)
    var size: UInt32 = 0
    let status = AudioObjectGetPropertyDataSize(objectID, &address, 0, nil, &size)
    guard status == noErr else {
        throw NoiseWatchError.coreAudio("AudioObjectGetPropertyDataSize(\(selector))", status)
    }
    return size
}

func readUInt32(_ objectID: AudioObjectID,
                _ selector: AudioObjectPropertySelector,
                scope: AudioObjectPropertyScope = globalScope) -> UInt32 {
    var address = propertyAddress(selector, scope: scope)
    var value: UInt32 = 0
    var size = UInt32(MemoryLayout<UInt32>.size)
    let status = AudioObjectGetPropertyData(objectID, &address, 0, nil, &size, &value)
    return status == noErr ? value : 0
}

func readPID(_ objectID: AudioObjectID) -> pid_t? {
    var address = propertyAddress(kAudioProcessPropertyPID)
    var value = pid_t(0)
    var size = UInt32(MemoryLayout<pid_t>.size)
    let status = AudioObjectGetPropertyData(objectID, &address, 0, nil, &size, &value)
    return status == noErr && value > 0 ? value : nil
}

func readCFString(_ objectID: AudioObjectID,
                  _ selector: AudioObjectPropertySelector) -> String {
    var address = propertyAddress(selector)
    var unmanaged: Unmanaged<CFString>?
    var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    let status = AudioObjectGetPropertyData(objectID, &address, 0, nil, &size, &unmanaged)
    guard status == noErr, let unmanaged else {
        return ""
    }
    return unmanaged.takeRetainedValue() as String
}

func processObjects() throws -> [AudioObjectID] {
    let size = try propertyDataSize(systemObject, kAudioHardwarePropertyProcessObjectList)
    guard size > 0 else { return [] }
    let count = Int(size) / MemoryLayout<AudioObjectID>.size
    var objects = Array(repeating: AudioObjectID(0), count: count)
    var address = propertyAddress(kAudioHardwarePropertyProcessObjectList)
    var mutableSize = size
    let status = AudioObjectGetPropertyData(systemObject, &address, 0, nil, &mutableSize, &objects)
    guard status == noErr else {
        throw NoiseWatchError.coreAudio("AudioObjectGetPropertyData(process list)", status)
    }
    return objects.filter { $0 != kAudioObjectUnknown }
}

func appInfo(pid: pid_t, fallbackBundleID: String) -> (String, String) {
    if let app = NSRunningApplication(processIdentifier: pid) {
        let name = app.localizedName ?? app.bundleIdentifier ?? fallbackBundleID
        let executable = app.executableURL?.lastPathComponent ?? ""
        return (name, executable)
    }
    return (fallbackBundleID.isEmpty ? "pid \(pid)" : fallbackBundleID, "")
}

func appNameForBundleID(_ bundleID: String) -> String {
    if let cached = appNameCache[bundleID] {
        return cached
    }

    if let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first {
        let name = app.localizedName ?? app.bundleIdentifier ?? bundleID
        appNameCache[bundleID] = name
        return name
    }

    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID),
       let bundle = Bundle(url: url) {
        if let displayName = bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String {
            appNameCache[bundleID] = displayName
            return displayName
        }
        if let name = bundle.object(forInfoDictionaryKey: "CFBundleName") as? String {
            appNameCache[bundleID] = name
            return name
        }
        let name = url.deletingPathExtension().lastPathComponent
        appNameCache[bundleID] = name
        return name
    }

    for base in applicationSearchRoots() {
        guard let enumerator = FileManager.default.enumerator(
            at: base,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else {
            continue
        }

        for case let url as URL in enumerator where url.pathExtension == "app" {
            guard let bundle = Bundle(url: url),
                  bundle.bundleIdentifier == bundleID else {
                continue
            }

            let name = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
                ?? url.deletingPathExtension().lastPathComponent
            appNameCache[bundleID] = name
            return name
        }
    }

    appNameCache[bundleID] = bundleID
    return bundleID
}

func applicationSearchRoots() -> [URL] {
    [
        URL(fileURLWithPath: "/Applications"),
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications"),
        URL(fileURLWithPath: "/System/Applications"),
    ]
}

func notificationPreferences() -> [String: NotificationPreference] {
    if let cached = notificationPreferenceCache {
        return cached
    }

    let plistURL = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Group Containers/group.com.apple.usernoted/Library/Preferences/group.com.apple.usernoted.plist")

    guard let data = try? Data(contentsOf: plistURL),
          let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
          let root = plist as? [String: Any],
          let apps = root["apps"] as? [[String: Any]] else {
        notificationPreferenceCache = [:]
        return [:]
    }

    var result: [String: NotificationPreference] = [:]
    for app in apps {
        guard let bundleID = app["bundle-id"] as? String else {
            continue
        }
        result[bundleID] = NotificationPreference(
            auth: numberValue(app["auth"]).map { Int(truncating: $0) },
            flags: numberValue(app["flags"]).map { UInt64(truncating: $0) },
            path: app["path"] as? String
        )
    }

    notificationPreferenceCache = result
    return result
}

func numberValue(_ value: Any?) -> NSNumber? {
    if let number = value as? NSNumber {
        return number
    }
    if let int = value as? Int {
        return NSNumber(value: int)
    }
    if let uint = value as? UInt64 {
        return NSNumber(value: uint)
    }
    return nil
}

func dataFromHex(_ hex: String) -> Data? {
    let trimmed = hex.trimmingCharacters(in: .whitespacesAndNewlines)
    guard trimmed.count.isMultiple(of: 2) else {
        return nil
    }

    var data = Data()
    data.reserveCapacity(trimmed.count / 2)

    var index = trimmed.startIndex
    while index < trimmed.endIndex {
        let next = trimmed.index(index, offsetBy: 2)
        guard let byte = UInt8(trimmed[index..<next], radix: 16) else {
            return nil
        }
        data.append(byte)
        index = next
    }

    return data
}

func notificationText(from hexData: String) -> (title: String, body: String, identifier: String) {
    guard let data = dataFromHex(hexData),
          let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
          let root = plist as? [String: Any],
          let request = root["req"] as? [String: Any] else {
        return ("", "", "")
    }

    return (
        title: request["titl"] as? String ?? "",
        body: request["body"] as? String ?? "",
        identifier: request["iden"] as? String ?? ""
    )
}

func snapshot() throws -> [AudioClient] {
    try processObjects().compactMap { objectID in
        guard let pid = readPID(objectID) else {
            return nil
        }
        let bundleID = readCFString(objectID, kAudioProcessPropertyBundleID)
        let (appName, executable) = appInfo(pid: pid, fallbackBundleID: bundleID)
        return AudioClient(
            objectID: objectID,
            pid: pid,
            bundleID: bundleID,
            appName: appName,
            executable: executable,
            isRunning: readUInt32(objectID, kAudioProcessPropertyIsRunning) != 0,
            isInput: readUInt32(objectID, kAudioProcessPropertyIsRunningInput) != 0,
            isOutput: readUInt32(objectID, kAudioProcessPropertyIsRunningOutput) != 0
        )
    }
}

func clearScreen() {
    print("\u{001B}[2J\u{001B}[H", terminator: "")
}

func age(_ date: Date?, now: Date) -> String {
    guard let date else { return "-" }
    let seconds = max(0, now.timeIntervalSince(date))
    if seconds < 1 { return "now" }
    if seconds < 60 { return String(format: "%.1fs", seconds) }
    return String(format: "%.0fm", seconds / 60)
}

func clip(_ value: String, _ width: Int) -> String {
    if value.count <= width { return value }
    guard width > 1 else { return "…" }
    return String(value.prefix(width - 1)) + "…"
}

func pad(_ value: String, _ width: Int) -> String {
    let clipped = clip(value, width)
    let missing = max(0, width - clipped.count)
    return clipped + String(repeating: " ", count: missing)
}

final class LogWatcher {
    private let lock = NSLock()
    private var lines: [String] = []
    private var pending = ""
    private let limit: Int
    private var process: Process?

    init(limit: Int = 40) {
        self.limit = limit
    }

    func start() throws {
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
            "--style",
            "compact",
            "--predicate",
            predicate,
        ]

        let pipe = Pipe()
        child.standardOutput = pipe
        child.standardError = pipe
        pipe.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard !data.isEmpty, let text = String(data: data, encoding: .utf8) else {
                return
            }
            self?.append(text)
        }

        try child.run()
        process = child
    }

    func recent(max count: Int) -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return Array(lines.suffix(count))
    }

    func stop() {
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
            guard !line.isEmpty, !line.contains("noise-watch") else {
                continue
            }
            lines.append(line)
        }

        if lines.count > limit {
            lines.removeFirst(lines.count - limit)
        }
    }

    deinit {
        stop()
    }
}

final class NotificationHistory {
    private var cached: [NotificationRecord] = []
    private var lastFetch = Date.distantPast
    private let refreshInterval: TimeInterval = 1
    private let dbPath: String

    init() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        dbPath = home
            .appendingPathComponent("Library/Group Containers/group.com.apple.usernoted/db2/db")
            .path
    }

    func recent(limit: Int = 10) -> [NotificationRecord] {
        let now = Date()
        guard now.timeIntervalSince(lastFetch) >= refreshInterval else {
            return Array(cached.prefix(limit))
        }
        lastFetch = now

        guard FileManager.default.fileExists(atPath: dbPath) else {
            cached = []
            return []
        }

        let query = """
        select coalesce(r.delivered_date, r.request_last_date, r.request_date),
               r.presented,
               r.style,
               a.identifier,
               hex(r.data)
        from record r
        join app a on a.app_id = r.app_id
        where coalesce(r.delivered_date, r.request_last_date, r.request_date) is not null
        order by 1 desc
        limit 20;
        """

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/sqlite3")
        process.arguments = [
            "-readonly",
            "-separator",
            "\t",
            dbPath,
            query,
        ]

        let output = Pipe()
        let error = Pipe()
        process.standardOutput = output
        process.standardError = error

        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            cached = []
            return []
        }

        guard process.terminationStatus == 0 else {
            cached = []
            return []
        }

        let data = output.fileHandleForReading.readDataToEndOfFile()
        guard let text = String(data: data, encoding: .utf8) else {
            cached = []
            return []
        }

        cached = text
            .split(separator: "\n")
            .compactMap { line in
                let fields = line.split(separator: "\t", omittingEmptySubsequences: false)
                guard fields.count >= 5, let appleSeconds = TimeInterval(fields[0]) else {
                    return nil
                }
                let date = Date(timeIntervalSince1970: appleSeconds + 978_307_200)
                let presented = fields[1] == "1"
                let style = Int(fields[2]) ?? 0
                let bundleID = String(fields[3])
                let text = notificationText(from: String(fields[4]))
                let preferences = notificationPreferences()[bundleID]
                return NotificationRecord(
                    deliveredAt: date,
                    presented: presented,
                    style: style,
                    bundleID: bundleID,
                    appName: appNameForBundleID(bundleID),
                    auth: preferences?.auth,
                    flags: preferences?.flags,
                    title: text.title,
                    body: text.body,
                    identifier: text.identifier
                )
            }

        return Array(cached.prefix(limit))
    }
}

func printNotifications(_ history: NotificationHistory?) {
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

func printLogHints(_ logWatcher: LogWatcher?) {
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

func printTable(_ seen: [pid_t: SeenClient],
                options: Options,
                notificationHistory: NotificationHistory?,
                logWatcher: LogWatcher?) {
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

    clearScreen()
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
        printNotifications(notificationHistory)
        printLogHints(logWatcher)
        return
    }

    for entry in rows {
        let client = entry.client
        let out = client.isOutput ? "YES" : "-"
        let run = client.isRunning ? "io" : "-"
        let last = age(entry.lastOutput, now: now)
        print([
            pad(String(client.pid), 6),
            pad(out, 5),
            pad(run, 7),
            pad(last, 8),
            pad(String(entry.outputTransitions), 5),
            pad(client.appName, 28),
            pad(client.executable, 18),
            clip(client.bundleID, 40),
        ].joined(separator: " "))
    }

    printNotifications(notificationHistory)
    printLogHints(logWatcher)
}

func jsonLine(_ client: AudioClient, entry: SeenClient) -> String {
    let payload: [String: Any] = [
        "timestamp": ISO8601DateFormatter().string(from: Date()),
        "pid": Int(client.pid),
        "app": client.appName,
        "executable": client.executable,
        "bundle_id": client.bundleID,
        "is_running": client.isRunning,
        "is_input": client.isInput,
        "is_output": client.isOutput,
        "output_transitions": entry.outputTransitions,
    ]
    let data = try! JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])
    return String(data: data, encoding: .utf8)!
}

func run() throws {
    let options = parseOptions()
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

    repeat {
        let now = Date()
        let clients = try snapshot()
        for client in clients {
            var entry = seen[client.pid] ?? SeenClient(
                client: client,
                firstSeen: now,
                lastSeen: now,
                lastOutput: nil,
                outputTransitions: 0,
                previousOutput: false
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
                print(jsonLine(entry.client, entry: entry))
            }
            fflush(stdout)
        } else {
            printTable(
                seen,
                options: options,
                notificationHistory: notificationHistory,
                logWatcher: logWatcher
            )
        }

        if options.once { break }
        Thread.sleep(forTimeInterval: options.interval)
    } while true

    logWatcher?.stop()
}

do {
    try run()
} catch {
    fputs("noise-watch: \(error)\n", stderr)
    exit(1)
}

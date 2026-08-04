import Foundation
import SQLite3

/// Notification Center (usernoted) db2 reader via the system SQLite library.
/// Shelling out to `/usr/bin/sqlite3` is deliberately avoided.
public final class NotificationHistory: @unchecked Sendable {
    private var cached: [NotificationRecord] = []
    private var lastFetch = Date.distantPast
    private let refreshInterval: TimeInterval
    private let dbPath: String
    private let preferences: () -> [String: NotificationPreference]

    /// Apple Cocoa absolute reference date offset from Unix epoch.
    public static let cocoaEpochOffset: TimeInterval = 978_307_200

    public init(
        refreshInterval: TimeInterval = 1,
        dbPath: String? = nil,
        preferences: @escaping () -> [String: NotificationPreference] = NotificationPreferences.load
    ) {
        self.refreshInterval = refreshInterval
        self.preferences = preferences
        if let dbPath {
            self.dbPath = dbPath
        } else {
            self.dbPath = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Group Containers/group.com.apple.usernoted/db2/db")
                .path
        }
    }

    public func recent(limit: Int = 10) -> [NotificationRecord] {
        let now = Date()
        guard now.timeIntervalSince(lastFetch) >= refreshInterval else {
            return Array(cached.prefix(limit))
        }
        lastFetch = now

        guard FileManager.default.fileExists(atPath: dbPath) else {
            cached = []
            return []
        }

        do {
            cached = try Self.fetchRecords(dbPath: dbPath, preferences: preferences())
        } catch {
            cached = []
        }
        return Array(cached.prefix(limit))
    }

    public static func fetchRecords(
        dbPath: String,
        preferences: [String: NotificationPreference],
        limit: Int = 20
    ) throws -> [NotificationRecord] {
        var db: OpaquePointer?
        let openFlags = SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX
        guard sqlite3_open_v2(dbPath, &db, openFlags, nil) == SQLITE_OK, let db else {
            throw NoiseWatchError.sqlite("unable to open notification database")
        }
        defer { sqlite3_close(db) }

        let sql = """
        SELECT coalesce(r.delivered_date, r.request_last_date, r.request_date),
               r.presented,
               r.style,
               a.identifier,
               r.data
        FROM record r
        JOIN app a ON a.app_id = r.app_id
        WHERE coalesce(r.delivered_date, r.request_last_date, r.request_date) IS NOT NULL
        ORDER BY 1 DESC
        LIMIT ?;
        """

        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw NoiseWatchError.sqlite(String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(statement) }

        sqlite3_bind_int(statement, 1, Int32(limit))

        var records: [NotificationRecord] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            let appleSeconds = sqlite3_column_double(statement, 0)
            let presented = sqlite3_column_int(statement, 1) == 1
            let style = Int(sqlite3_column_int(statement, 2))
            let bundleID = sqlite3_column_text(statement, 3).map { String(cString: $0) } ?? ""
            let blobBytes = sqlite3_column_bytes(statement, 4)
            let data: Data
            if let blobPointer = sqlite3_column_blob(statement, 4), blobBytes > 0 {
                data = Data(bytes: blobPointer, count: Int(blobBytes))
            } else {
                data = Data()
            }

            let text = notificationText(from: data)
            let preference = preferences[bundleID]
            records.append(
                NotificationRecord(
                    deliveredAt: Date(timeIntervalSince1970: appleSeconds + cocoaEpochOffset),
                    presented: presented,
                    style: style,
                    bundleID: bundleID,
                    appName: AppNames.displayName(forBundleID: bundleID),
                    auth: preference?.auth,
                    flags: preference?.flags,
                    title: text.title,
                    body: text.body,
                    identifier: text.identifier
                )
            )
        }
        return records
    }

    public static func notificationText(from data: Data) -> (title: String, body: String, identifier: String) {
        guard
            let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
            let root = plist as? [String: Any],
            let request = root["req"] as? [String: Any]
        else {
            return ("", "", "")
        }
        return (
            title: request["titl"] as? String ?? "",
            body: request["body"] as? String ?? "",
            identifier: request["iden"] as? String ?? ""
        )
    }
}

public enum NotificationPreferences {
    public static func load() -> [String: NotificationPreference] {
        let plistURL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(
                "Library/Group Containers/group.com.apple.usernoted/Library/Preferences/group.com.apple.usernoted.plist"
            )

        guard
            let data = try? Data(contentsOf: plistURL),
            let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
            let root = plist as? [String: Any],
            let apps = root["apps"] as? [[String: Any]]
        else {
            return [:]
        }

        var result: [String: NotificationPreference] = [:]
        for app in apps {
            guard let bundleID = app["bundle-id"] as? String else { continue }
            result[bundleID] = NotificationPreference(
                auth: numberValue(app["auth"]).map { Int(truncating: $0) },
                flags: numberValue(app["flags"]).map { UInt64(truncating: $0) },
                path: app["path"] as? String
            )
        }
        return result
    }

    private static func numberValue(_ value: Any?) -> NSNumber? {
        if let number = value as? NSNumber { return number }
        if let int = value as? Int { return NSNumber(value: int) }
        if let uint = value as? UInt64 { return NSNumber(value: uint) }
        return nil
    }
}

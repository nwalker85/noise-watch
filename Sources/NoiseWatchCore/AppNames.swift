import AppKit
import Darwin
import Foundation

public enum AppNames {
    private static var cache: [String: String] = [:]
    private static let lock = NSLock()

    public static func identity(pid: pid_t, fallbackBundleID: String) -> (name: String, executable: String) {
        if let app = NSRunningApplication(processIdentifier: pid) {
            let name = app.localizedName ?? app.bundleIdentifier ?? fallbackBundleID
            let executable = app.executableURL?.lastPathComponent ?? executableName(for: pid) ?? ""
            return (name.isEmpty ? fallbackName(pid: pid, bundleID: fallbackBundleID) : name, executable)
        }

        let executable = executableName(for: pid) ?? ""
        if !fallbackBundleID.isEmpty {
            return (displayName(forBundleID: fallbackBundleID), executable)
        }
        if !executable.isEmpty {
            return (executable, executable)
        }
        return ("pid \(pid)", "")
    }

    public static func displayName(forBundleID bundleID: String) -> String {
        lock.lock()
        defer { lock.unlock() }

        if let cached = cache[bundleID] {
            return cached
        }

        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first {
            let name = app.localizedName ?? app.bundleIdentifier ?? bundleID
            cache[bundleID] = name
            return name
        }

        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID),
           let bundle = Bundle(url: url) {
            let name = (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String)
                ?? url.deletingPathExtension().lastPathComponent
            cache[bundleID] = name
            return name
        }

        cache[bundleID] = bundleID
        return bundleID
    }

    private static func fallbackName(pid: pid_t, bundleID: String) -> String {
        if !bundleID.isEmpty { return displayName(forBundleID: bundleID) }
        return executableName(for: pid) ?? "pid \(pid)"
    }

    private static func executableName(for pid: pid_t) -> String? {
        var path = [CChar](repeating: 0, count: Int(MAXPATHLEN))
        let length = proc_pidpath(pid, &path, UInt32(path.count))
        guard length > 0 else { return nil }
        return URL(fileURLWithFileSystemRepresentation: path, isDirectory: false, relativeTo: nil)
            .lastPathComponent
    }
}

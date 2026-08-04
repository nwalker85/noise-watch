import Foundation

public let noiseWatchVersion = "0.3.0"

public struct AudioClient: Hashable, Sendable {
    public let objectID: UInt32
    public let pid: pid_t
    public let bundleID: String
    public let appName: String
    public let executable: String
    public let isRunning: Bool
    public let isInput: Bool
    public let isOutput: Bool

    public init(
        objectID: UInt32,
        pid: pid_t,
        bundleID: String,
        appName: String,
        executable: String,
        isRunning: Bool,
        isInput: Bool,
        isOutput: Bool
    ) {
        self.objectID = objectID
        self.pid = pid
        self.bundleID = bundleID
        self.appName = appName
        self.executable = executable
        self.isRunning = isRunning
        self.isInput = isInput
        self.isOutput = isOutput
    }
}

public struct SeenClient: Sendable {
    public var client: AudioClient
    public var firstSeen: Date
    public var lastSeen: Date
    public var lastOutput: Date?
    public var outputTransitions: Int
    public var previousOutput: Bool

    public init(
        client: AudioClient,
        firstSeen: Date,
        lastSeen: Date,
        lastOutput: Date? = nil,
        outputTransitions: Int = 0,
        previousOutput: Bool = false
    ) {
        self.client = client
        self.firstSeen = firstSeen
        self.lastSeen = lastSeen
        self.lastOutput = lastOutput
        self.outputTransitions = outputTransitions
        self.previousOutput = previousOutput
    }
}

public struct NotificationRecord: Sendable {
    public let deliveredAt: Date
    public let presented: Bool
    public let style: Int
    public let bundleID: String
    public let appName: String
    public let auth: Int?
    public let flags: UInt64?
    public let title: String
    public let body: String
    public let identifier: String
}

public struct NotificationPreference: Sendable {
    public let auth: Int?
    public let flags: UInt64?
    public let path: String?
}

public enum NoiseWatchError: Error, CustomStringConvertible, Sendable {
    case coreAudio(String, OSStatus)
    case sqlite(String)

    public var description: String {
        switch self {
        case let .coreAudio(action, status):
            return "\(action) failed: \(status)"
        case let .sqlite(message):
            return message
        }
    }
}

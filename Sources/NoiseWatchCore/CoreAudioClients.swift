import AppKit
import CoreAudio
import Foundation

private let systemObject = AudioObjectID(kAudioObjectSystemObject)
private let globalScope = AudioObjectPropertyScope(kAudioObjectPropertyScopeGlobal)
private let mainElement = AudioObjectPropertyElement(kAudioObjectPropertyElementMain)

public enum CoreAudioClients {
    public static func snapshot() throws -> [AudioClient] {
        try processObjects().compactMap { objectID in
            guard let pid = readPID(objectID) else { return nil }
            let bundleID = readCFString(objectID, kAudioProcessPropertyBundleID)
            let identity = AppNames.identity(pid: pid, fallbackBundleID: bundleID)
            return AudioClient(
                objectID: objectID,
                pid: pid,
                bundleID: bundleID,
                appName: identity.name,
                executable: identity.executable,
                isRunning: readUInt32(objectID, kAudioProcessPropertyIsRunning) != 0,
                isInput: readUInt32(objectID, kAudioProcessPropertyIsRunningInput) != 0,
                isOutput: readUInt32(objectID, kAudioProcessPropertyIsRunningOutput) != 0
            )
        }
    }
}

private func propertyAddress(
    _ selector: AudioObjectPropertySelector,
    scope: AudioObjectPropertyScope = globalScope
) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(
        mSelector: selector,
        mScope: scope,
        mElement: mainElement
    )
}

private func propertyDataSize(
    _ objectID: AudioObjectID,
    _ selector: AudioObjectPropertySelector,
    scope: AudioObjectPropertyScope = globalScope
) throws -> UInt32 {
    var address = propertyAddress(selector, scope: scope)
    var size: UInt32 = 0
    let status = AudioObjectGetPropertyDataSize(objectID, &address, 0, nil, &size)
    guard status == noErr else {
        throw NoiseWatchError.coreAudio("AudioObjectGetPropertyDataSize(\(selector))", status)
    }
    return size
}

private func readUInt32(
    _ objectID: AudioObjectID,
    _ selector: AudioObjectPropertySelector,
    scope: AudioObjectPropertyScope = globalScope
) -> UInt32 {
    var address = propertyAddress(selector, scope: scope)
    var value: UInt32 = 0
    var size = UInt32(MemoryLayout<UInt32>.size)
    let status = AudioObjectGetPropertyData(objectID, &address, 0, nil, &size, &value)
    return status == noErr ? value : 0
}

private func readPID(_ objectID: AudioObjectID) -> pid_t? {
    var address = propertyAddress(kAudioProcessPropertyPID)
    var value = pid_t(0)
    var size = UInt32(MemoryLayout<pid_t>.size)
    let status = AudioObjectGetPropertyData(objectID, &address, 0, nil, &size, &value)
    return status == noErr && value > 0 ? value : nil
}

private func readCFString(
    _ objectID: AudioObjectID,
    _ selector: AudioObjectPropertySelector
) -> String {
    var address = propertyAddress(selector)
    var unmanaged: Unmanaged<CFString>?
    var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    let status = AudioObjectGetPropertyData(objectID, &address, 0, nil, &size, &unmanaged)
    guard status == noErr, let unmanaged else { return "" }
    return unmanaged.takeRetainedValue() as String
}

private func processObjects() throws -> [AudioObjectID] {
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

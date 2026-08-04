import Foundation
import NoiseWatchCore
import XCTest

final class NotificationTextTests: XCTestCase {
    func testParsesUserNotedRequestPlist() throws {
        let request: [String: Any] = [
            "req": [
                "titl": "Cursor",
                "body": "Subagent finished",
                "iden": "example-id",
            ]
        ]
        let data = try PropertyListSerialization.data(fromPropertyList: request, format: .binary, options: 0)
        let text = NotificationHistory.notificationText(from: data)
        XCTAssertEqual(text.title, "Cursor")
        XCTAssertEqual(text.body, "Subagent finished")
        XCTAssertEqual(text.identifier, "example-id")
    }

    func testEmptyDataReturnsEmptyFields() {
        let text = NotificationHistory.notificationText(from: Data())
        XCTAssertEqual(text.title, "")
        XCTAssertEqual(text.body, "")
        XCTAssertEqual(text.identifier, "")
    }

    func testCocoaEpochOffsetIsStable() {
        XCTAssertEqual(NotificationHistory.cocoaEpochOffset, 978_307_200)
    }
}

final class FormatTests: XCTestCase {
    func testJSONLineIsValidObject() throws {
        let client = AudioClient(
            objectID: 1,
            pid: 42,
            bundleID: "com.example.app",
            appName: "Example",
            executable: "Example",
            isRunning: true,
            isInput: false,
            isOutput: true
        )
        let entry = SeenClient(client: client, firstSeen: Date(), lastSeen: Date(), outputTransitions: 2)
        let line = try XCTUnwrap(Format.jsonLine(entry))
        let data = Data(line.utf8)
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["pid"] as? Int, 42)
        XCTAssertEqual(object["bundle_id"] as? String, "com.example.app")
        XCTAssertNotNil(object["timestamp"] as? String)
    }

    func testVersionConstantIsSemVerShaped() {
        XCTAssertTrue(noiseWatchVersion.contains("."))
    }
}


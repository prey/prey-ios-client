//
//  SensitiveLogTests.swift
//  PreyTests
//
//  Copyright (c) 2026 Prey, Inc. All rights reserved.
//

import XCTest
@testable import Prey

/// prey.log can be copied off the device and retrieved from the panel, so no secret may reach it.
final class SensitiveLogTests: XCTestCase {
    private let secret = "secret-\(UUID().uuidString)"

    func testRequestBody_isNotLogged() throws {
        var request = try URLRequest(url: XCTUnwrap(URL(string: "data:text/plain,ok")))
        request.httpMethod = "POST"
        request.httpBody = Data(secret.utf8)
        let done = expectation(description: "completion")

        PreyHTTPClient.sharedInstance.performRequest(request) { _, _, _ in done.fulfill() }

        wait(for: [done], timeout: 10)
        XCTAssertFalse(try log().contains(secret))
    }

    func testRotatedLogs_fromOldVersions_areRemoved() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        for name in ["prey.log", "prey.log.1", "prey.log.2", "other.txt"] {
            try Data().write(to: folder.appendingPathComponent(name))
        }

        removeRotatedPreyLogs(in: folder)

        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path).sorted(), ["other.txt", "prey.log"])
    }

    func testPushPayload_isNotLogged() throws {
        PreyNotification.sharedInstance.didReceiveRemoteNotifications(["token": secret]) { _ in }

        XCTAssertFalse(try log().contains(secret))
    }

    func testHTTPClient_leavesCertificateChecksToTheSystem() {
        let challenge = #selector(URLSessionDelegate.urlSession(_:didReceive:completionHandler:))

        XCTAssertFalse(PreyHTTPClient.sharedInstance.responds(to: challenge))
    }

    /// Writes happen on a background queue; wait for a marker written after everything else.
    private func log() throws -> String {
        let marker = UUID().uuidString
        PreyLogger(marker)
        for _ in 0 ..< 50 {
            let text = try String(decoding: Data(contentsOf: getPreyLogFileURL()), as: UTF8.self)
            if text.contains(marker) { return text }
            Thread.sleep(forTimeInterval: 0.1)
        }
        XCTFail("The log was never written")
        return ""
    }
}

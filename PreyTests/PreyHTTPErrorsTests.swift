//
//  PreyHTTPErrorsTests.swift
//  PreyTests
//
//  Copyright (c) 2026 Prey, Inc. All rights reserved.
//

import XCTest
@testable import Prey

final class PreyHTTPErrorsTests: XCTestCase {
    private var alerts: [(title: String, message: String)] = []
    private var wasRegistered = false

    override func setUp() {
        super.setUp()
        wasRegistered = PreyConfig.sharedInstance.isRegistered
        PreyConfig.sharedInstance.isRegistered = false
        PreyHTTPResponse.showAlert = { self.alerts.append(($1, $0)) }
    }

    override func tearDown() {
        PreyConfig.sharedInstance.isRegistered = wasRegistered
        PreyHTTPResponse.showAlert = { displayErrorAlert($0, titleMessage: $1) }
        super.tearDown()
    }

    // MARK: Log in

    func testLogIn_connectionLost_doesNotBlameThePassword() {
        XCTAssertFalse(respond(to: .logIn, error: URLError(.notConnectedToInternet)))

        XCTAssertEqual(alerts.first?.title, "We couldn't log you in".localized)
        XCTAssertEqual(alerts.first?.message, "Check your connection and try again.".localized)
    }

    func testLogIn_wrongCredentials_saysSoInAnyServerLanguage() {
        for body in [#"{"error":["Invalid Credentials"]}"#, #"{"error":["Credenciales inválidas"]}"#, ""] {
            alerts = []
            XCTAssertFalse(respond(to: .logIn, status: 401, body: body))
            XCTAssertEqual(alerts.map(\.message), ["Incorrect email or password. Check them and try again.".localized])
        }
    }

    func testLogIn_serverFails_asksToRetryLater() {
        for code in [500, 502, 503] {
            alerts = []
            XCTAssertFalse(respond(to: .logIn, status: code))
            XCTAssertEqual(alerts.map(\.message), ["Our servers aren't responding. Try again in a few minutes.".localized])
        }
    }

    func testConfirmPassword_wrong_mentionsOnlyThePassword() {
        PreyConfig.sharedInstance.isRegistered = true

        XCTAssertFalse(respond(to: .getToken, status: 401))

        XCTAssertEqual(alerts.first?.title, "We couldn't confirm your password".localized)
        XCTAssertEqual(alerts.first?.message, "Incorrect password. Check it and try again.".localized)
    }

    func testBackgroundSync_fails_staysSilent() {
        for type in [RequestType.logIn, .getToken] {
            XCTAssertFalse(respond(to: type, status: 503, isBackground: true))
            XCTAssertFalse(respond(to: type, status: 401, isBackground: true))
            XCTAssertFalse(respond(to: type, error: URLError(.timedOut), isBackground: true))
        }

        XCTAssertTrue(alerts.isEmpty)
    }

    // MARK: Delete device

    func testDelete_alreadyDeletedInThePanel_succeeds() {
        XCTAssertTrue(respond(to: .deleteDevice, status: 406))

        XCTAssertTrue(alerts.isEmpty)
    }

    func testDelete_connectionLost_saysTheDeviceIsStillThere() {
        XCTAssertFalse(respond(to: .deleteDevice, error: URLError(.notConnectedToInternet)))

        XCTAssertEqual(alerts.map(\.message), ["It's still in your account. Check your connection and try again.".localized])
    }

    func testDelete_serverFails_doesNotBlameTheConnection() {
        XCTAssertFalse(respond(to: .deleteDevice, status: 422))

        XCTAssertEqual(alerts.map(\.message), ["It's still in your account. Try again in a few minutes.".localized])
    }

    // MARK: Helpers

    private func respond(to type: RequestType, status: Int = 0, body: String = "", error: Error? = nil, isBackground: Bool = false) -> Bool {
        var isSuccess: Bool?
        let handler = PreyHTTPResponse.checkResponse(type, preyAction: nil, isBackground: isBackground) { isSuccess = $0 }
        let response = HTTPURLResponse(url: URL(string: "https://prey.invalid")!, statusCode: status, httpVersion: nil, headerFields: nil)
        handler(Data(body.utf8), error == nil ? response : nil, error)
        return isSuccess ?? true
    }
}

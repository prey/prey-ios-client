//
//  PreyHTTPErrorsTests.swift
//  PreyTests
//
//  Copyright (c) 2026 Prey, Inc. All rights reserved.
//

import XCTest
@testable import Prey

final class PreyHTTPErrorsTests: XCTestCase {
    // MARK: Retries

    func testRequest_serverStaysUnavailable_completesAfterLastRetry() {
        StubProtocol.result = .success(503)

        let response = send()

        XCTAssertEqual((response?.response as? HTTPURLResponse)?.statusCode, 503)
    }

    func testRequest_connectionStaysLost_completesWithTheError() {
        StubProtocol.result = .failure(URLError(.networkConnectionLost))

        let response = send()

        XCTAssertEqual((response?.error as? URLError)?.code, .networkConnectionLost)
    }

    // MARK: Messages

    func testLogInError_connectionLost_doesNotBlameThePassword() {
        let text = PreyHTTPResponse.logInErrorText(URLError(.notConnectedToInternet), statusCode: nil, serverMessage: nil, isSigningIn: true)

        XCTAssertEqual(text.title, "We couldn't log you in".localized)
        XCTAssertEqual(text.message, "Check your connection and try again.".localized)
    }

    func testLogInError_wrongCredentials_saysSo() {
        for message in [nil, "Error", "Invalid Credentials"] {
            let text = PreyHTTPResponse.logInErrorText(nil, statusCode: 401, serverMessage: message, isSigningIn: true)
            XCTAssertEqual(text.message, "Incorrect email or password. Check them and try again.".localized)
        }
    }

    func testLogInError_serverGivesAnotherReason_showsIt() {
        let text = PreyHTTPResponse.logInErrorText(nil, statusCode: 401, serverMessage: "Verify your account", isSigningIn: true)

        XCTAssertEqual(text.message, "Verify your account")
    }

    func testLogInError_confirmingPassword_mentionsOnlyThePassword() {
        let text = PreyHTTPResponse.logInErrorText(nil, statusCode: 401, serverMessage: nil, isSigningIn: false)

        XCTAssertEqual(text.title, "We couldn't confirm your password".localized)
        XCTAssertEqual(text.message, "Incorrect password. Check it and try again.".localized)
    }

    func testLogInError_serverFails_asksToRetryLater() {
        for code in [500, 502, 503] {
            let text = PreyHTTPResponse.logInErrorText(nil, statusCode: code, serverMessage: nil, isSigningIn: true)
            XCTAssertEqual(text.message, "Our servers aren't responding. Try again in a few minutes.".localized)
        }
    }

    // MARK: Helpers

    private func send() -> (response: URLResponse?, error: Error?)? {
        let client = PreyHTTPClient(protocolClasses: [StubProtocol.self], retryRequest: 0)
        let done = expectation(description: "completion")
        var result: (URLResponse?, Error?)?
        client.performRequest(URLRequest(url: URL(string: "https://prey.invalid")!)) { _, response, error in
            result = (response, error)
            done.fulfill()
        }
        wait(for: [done], timeout: 5)
        return result
    }
}

private final class StubProtocol: URLProtocol {
    static var result: Result<Int, URLError> = .success(200)

    override class func canInit(with _: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        switch Self.result {
        case let .success(status):
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocolDidFinishLoading(self)
        case let .failure(error):
            client?.urlProtocol(self, didFailWithError: error)
        }
    }
}

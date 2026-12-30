//
//  PreyHTTPClientTests.swift
//  PreyTests
//
//  Copyright (c) 2026 Prey, Inc. All rights reserved.
//

import XCTest
@testable import Prey

final class PreyHTTPClientTests: XCTestCase {
    func testRequest_serverStaysUnavailable_completesAfterLastRetry() {
        StubProtocol.results = [.success(503)]

        let result = send(with: PreyHTTPClient(protocolClasses: [StubProtocol.self], retryRequest: 0))

        XCTAssertEqual((result?.response as? HTTPURLResponse)?.statusCode, 503)
    }

    func testRequest_connectionStaysLost_completesWithTheError() {
        StubProtocol.results = [.failure(URLError(.networkConnectionLost))]

        let result = send(with: PreyHTTPClient(protocolClasses: [StubProtocol.self], retryRequest: 0))

        XCTAssertEqual((result?.error as? URLError)?.code, .networkConnectionLost)
    }

    func testRequest_recoversOnRetry_completesOnce() {
        StubProtocol.results = [.success(503), .success(200)]

        let result = send(with: PreyHTTPClient(protocolClasses: [StubProtocol.self], retryRequest: 1))

        XCTAssertEqual((result?.response as? HTTPURLResponse)?.statusCode, 200)
    }

    func testRequest_withoutRetries_answersRightAway() {
        StubProtocol.results = [.success(503), .success(200)]

        let result = send(with: PreyHTTPClient(protocolClasses: [StubProtocol.self]), maxRetries: 0)

        XCTAssertEqual((result?.response as? HTTPURLResponse)?.statusCode, 503)
    }

    private func send(with client: PreyHTTPClient, maxRetries: Int? = nil) -> (response: URLResponse?, error: Error?)? {
        let done = expectation(description: "completion")
        done.assertForOverFulfill = true
        var result: (URLResponse?, Error?)?
        client.performRequest(URLRequest(url: URL(string: "https://prey.invalid")!), maxRetries: maxRetries) { _, response, error in
            result = (response, error)
            done.fulfill()
        }
        wait(for: [done], timeout: 5)
        return result
    }
}

private final class StubProtocol: URLProtocol {
    /// Answers in order; the last one repeats.
    static var results: [Result<Int, URLError>] = []

    override static func canInit(with _: URLRequest) -> Bool { true }
    override static func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let result = Self.results.count > 1 ? Self.results.removeFirst() : Self.results[0]
        switch result {
        case let .success(status):
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocolDidFinishLoading(self)
        case let .failure(error):
            client?.urlProtocol(self, didFailWithError: error)
        }
    }
}

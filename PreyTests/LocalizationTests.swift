//
//  LocalizationTests.swift
//  PreyTests
//
//  Copyright (c) 2026 Prey, Inc. All rights reserved.
//

import XCTest
@testable import Prey

final class LocalizationTests: XCTestCase {
    /// A missing key fails silently in the app: people using Spanish just see English.
    func testLocalizable_everyKeyUsedInCode_isTranslated() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let folder = root.appendingPathComponent("Prey/Classes")
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).filter { $0.pathExtension == "swift" }
        XCTAssertGreaterThan(files.count, 20)
        let pattern = try NSRegularExpression(pattern: #""((?:[^"\\]|\\.)*)"\.localized"#)

        var keys = Set<String>()
        for file in files {
            let code = try String(contentsOf: file, encoding: .utf8)
            for match in pattern.matches(in: code, range: NSRange(code.startIndex..., in: code)) {
                let key = String(code[Range(match.range(at: 1), in: code)!])
                // Interpolated keys only exist at run time.
                if !key.contains(#"\("#) { keys.insert(key.replacingOccurrences(of: #"\n"#, with: "\n")) }
            }
        }

        for language in ["en", "es"] {
            let path = try XCTUnwrap(Bundle.main.path(forResource: "Localizable", ofType: "strings", inDirectory: nil, forLocalization: language))
            let table = try XCTUnwrap(NSDictionary(contentsOfFile: path) as? [String: String])
            XCTAssertEqual(keys.filter { table[$0] == nil }.sorted(), [], language)
        }
    }
}

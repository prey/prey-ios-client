//
//  DeviceAuthTests.swift
//  PreyTests
//
//  Copyright (c) 2026 Prey, Inc. All rights reserved.
//

import CoreLocation
import XCTest
@testable import Prey

final class DeviceAuthTests: XCTestCase {
    func testIsProtected_onlyWithAlways() {
        XCTAssertTrue(DeviceAuth.isProtected(by: .authorizedAlways))
        for status in [CLAuthorizationStatus.authorizedWhenInUse, .denied, .restricted, .notDetermined] {
            XCTAssertFalse(DeviceAuth.isProtected(by: status), "\(status.rawValue)")
        }
    }

    func testAccess_describesEachPermission() {
        let expected: [(CLAuthorizationStatus, HomeModel.LocationAccess)] = [
            (.authorizedAlways, .always), (.authorizedWhenInUse, .whileUsing), (.denied, .off), (.restricted, .off), (.notDetermined, .notAsked)
        ]
        for (status, access) in expected {
            XCTAssertEqual(DeviceAuth.access(for: status), access)
        }
    }

    func testPermissionAnswer_whileIOSIsAsking_isNil() {
        XCTAssertNil(DeviceAuth.permissionAnswer(for: .notDetermined))
    }

    func testPermissionAnswer_whenInUse_letsThePersonContinue() {
        XCTAssertEqual(DeviceAuth.permissionAnswer(for: .authorizedWhenInUse), true)
        XCTAssertEqual(DeviceAuth.permissionAnswer(for: .authorizedAlways), true)
        XCTAssertEqual(DeviceAuth.permissionAnswer(for: .denied), false)
        XCTAssertEqual(DeviceAuth.permissionAnswer(for: .restricted), false)
    }
}

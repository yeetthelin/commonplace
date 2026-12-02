import XCTest
@testable import CommonplaceCore

final class SmokeTests: XCTestCase {
    func testAppGroupIDLooksValid() {
        XCTAssertTrue(AppConfig.appGroupID.hasPrefix("group."))
        XCTAssertTrue(AppConfig.appGroupID.hasSuffix(".commonplace"))
    }
}

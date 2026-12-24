import XCTest
@testable import SharedModels

final class SharedModelsTests: XCTestCase {
    func testAppConstantsBundleID() {
        XCTAssertEqual(AppConstants.bundleID, "com.ethanshen.msgguard")
        XCTAssertEqual(AppConstants.appGroupID, "group.com.ethanshen.msgguard")
    }

    func testFilterConfigDefaults() {
        let config = FilterConfig()
        XCTAssertEqual(config.locale, "zh-Hans")
        XCTAssertTrue(config.otpProtectionEnabled)
    }
}

final class MailSpamActionPolicyTests: XCTestCase {
    func testDefaultIsSafeMoveToJunk() {
        XCTAssertEqual(MailSpamActionPolicy.defaultPolicy, .moveToJunk)
        XCTAssertEqual(MailSpamActionPolicy.resolve(storedValue: nil), .moveToJunk)
        XCTAssertEqual(MailSpamActionPolicy.resolve(storedValue: ""), .moveToJunk)
        XCTAssertEqual(MailSpamActionPolicy.resolve(storedValue: "   "), .moveToJunk)
    }

    func testKnownRawValuesRoundTrip() {
        for policy in MailSpamActionPolicy.allCases {
            XCTAssertEqual(MailSpamActionPolicy.resolve(storedValue: policy.rawValue), policy)
        }
        XCTAssertEqual(Set(MailSpamActionPolicy.allCases.map(\.rawValue)), ["flag", "moveToJunk", "moveToTrash"])
    }

    func testLegacyAliases() {
        XCTAssertEqual(MailSpamActionPolicy.resolve(storedValue: "trash"), .moveToTrash)
        XCTAssertEqual(MailSpamActionPolicy.resolve(storedValue: " MoveToTrash "), .moveToTrash)
        XCTAssertEqual(MailSpamActionPolicy.resolve(storedValue: "junk"), .moveToJunk)
        XCTAssertEqual(MailSpamActionPolicy.resolve(storedValue: "markOnly"), .flag)
    }

    func testUnknownValueFallsBackToDefault() {
        XCTAssertEqual(MailSpamActionPolicy.resolve(storedValue: "explode"), .defaultPolicy)
    }
}

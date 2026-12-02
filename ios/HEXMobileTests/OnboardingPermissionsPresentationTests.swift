import XCTest
@testable import HEX

final class OnboardingPermissionsPresentationTests: XCTestCase {
    func testKeyboardPermissionRowOnlyChecksAfterFullAccessIsReportedOn() {
        XCTAssertTrue(OnboardingPermissionsPresentation.keyboardRowDone(fullAccess: .on))
        XCTAssertFalse(OnboardingPermissionsPresentation.keyboardRowDone(fullAccess: .off))
        XCTAssertFalse(OnboardingPermissionsPresentation.keyboardRowDone(fullAccess: .unconfirmed))
    }
}

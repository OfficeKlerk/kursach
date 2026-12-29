import Domain
import XCTest
@testable import StuddyBuddy

final class LaunchTests: XCTestCase {
    @MainActor
    func testRetryAfterConnectionFailure() async {
        let model = LaunchModel()
        await model.check { throw BuddyError.offline }
        XCTAssertEqual(model.state, .offline(BuddyError.offline.localizedDescription))
        model.retry()
        await model.check { nil }
        XCTAssertEqual(model.state, .signIn)
    }

    @MainActor
    func testFirstLoginProfileAndSessionExpiry() async {
        let model = LaunchModel()
        var profile = BuddyProfile(displayName: "Соня")
        await model.check { profile }
        XCTAssertEqual(model.state, .onboarding(profile))
        profile.institution = "ВШЭ"
        model.accept(profile)
        XCTAssertEqual(model.state, .home(profile))
        model.signedOut()
        XCTAssertEqual(model.state, .signIn)
    }

    @MainActor
    func testRestoredProfileOpensHome() async {
        let model = LaunchModel()
        var profile = BuddyProfile(displayName: "Соня")
        profile.institution = "ВШЭ"
        await model.check { profile }
        XCTAssertEqual(model.state, .home(profile))
    }

    @MainActor
    func testLateRestoreDoesNotOverrideLogout() async {
        let model = LaunchModel()
        await model.check {
            model.signedOut()
            return BuddyProfile(displayName: "Соня")
        }
        XCTAssertEqual(model.state, .signIn)
    }

    func testBuildSettingsReachApp() {
        let bundle = Bundle.main
        XCTAssertNotNil(bundle.object(forInfoDictionaryKey: "CFBundleVersion"))
        let address = bundle.object(forInfoDictionaryKey: "API_BASE_URL") as? String
        XCTAssertTrue(address?.hasPrefix("https://") == true)
        XCTAssertTrue(address?.hasSuffix("/api/v1") == true)
    }
}

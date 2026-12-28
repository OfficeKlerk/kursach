import Domain
import XCTest
@testable import StuddyBuddy

final class LaunchTests: XCTestCase {
    @MainActor
    func testRetryAfterConnectionFailure() async {
        let model = LaunchModel(probe: RetryProbe(), version: "1 (1)")
        await model.check()
        XCTAssertEqual(model.state, .offline)
        await model.check()
        XCTAssertEqual(model.state, .ready)
    }

    @MainActor
    func testMissingServerDoesNotReportSuccess() async {
        let model = LaunchModel(probe: nil, version: "1 (1)")
        await model.check()
        XCTAssertEqual(model.state, .unconfigured)
    }

    func testBuildSettingsReachApp() {
        let bundle = Bundle.main
        XCTAssertNotNil(bundle.object(forInfoDictionaryKey: "CFBundleVersion"))
        let address = bundle.object(forInfoDictionaryKey: "API_BASE_URL") as? String
        XCTAssertTrue(address?.hasPrefix("https://") == true)
        XCTAssertTrue(address?.hasSuffix("/api/v1") == true)
    }
}

private actor RetryProbe: ServerProbe {
    private var first = true

    func check() async throws {
        if first {
            first = false
            throw URLError(.notConnectedToInternet)
        }
    }
}

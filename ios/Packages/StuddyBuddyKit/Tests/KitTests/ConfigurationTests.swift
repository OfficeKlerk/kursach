import APIClient
import Domain
import Testing

@Test func readinessUsesServerRoot() throws {
    let config = try #require(APIConfiguration(baseURL: "https://localhost:7081/api/v1"))
    #expect(config.readinessURL.absoluteString == "https://localhost:7081/health/ready")
}

@Test(arguments: ["http://localhost/api/v1", "https://staging.invalid/api/v1", "https://host/api/v1?token=value",
                  "https://user@site.org/api/v1", "https://host/api/v1/api/v1", ""])
func rejectsInvalidConfiguration(_ address: String) {
    #expect(APIConfiguration(baseURL: address) == nil)
}

@Test func entryPointRequiresSessionBeforeProfile() {
    #expect(RootRoute(hasSession: false, hasProfile: true) == .signIn)
    #expect(RootRoute(hasSession: true, hasProfile: false) == .onboarding)
    #expect(RootRoute(hasSession: true, hasProfile: true) == .home)
}

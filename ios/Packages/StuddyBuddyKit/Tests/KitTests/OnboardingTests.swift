import Domain
import Foundation
@testable import FeatureProfile
import Testing

struct OnboardingTests {
    @Test
    func requiredFieldsAgreeWithStartupRouting() {
        var profile = BuddyProfile(displayName: "  \n")
        #expect(ProfileStep.personal.error(in: profile) != nil)
        #expect(!profile.isComplete)
        profile.displayName = "Соня"
        profile.institution = "  "
        #expect(ProfileStep.personal.error(in: profile) == nil)
        #expect(ProfileStep.education.error(in: profile) != nil)
        #expect(!profile.isComplete)
        profile.institution = "ВШЭ"
        #expect(profile.isComplete)
        #expect(ProfileStep.allCases.allSatisfy { $0.error(in: profile) == nil })
    }

    @Test(arguments: ["", "@student_123", "student_123", " abc "])
    func validOptionalTelegram(_ name: String) {
        var profile = BuddyProfile()
        profile.telegram = name
        #expect(ProfileStep.about.error(in: profile) == nil)
    }

    @Test(arguments: ["https://t.me/student", "@@", "a b", "a?b", "@ab", String(repeating: "a", count: 33)])
    func invalidTelegramIsRejectedBeforeUpload(_ name: String) {
        var profile = BuddyProfile()
        profile.telegram = name
        #expect(ProfileStep.about.error(in: profile) != nil)
    }

    @Test
    func dateIsCheckedOnStepOneWithTheSameLimitsAsTheServer() throws {
        let today = try Date.ISO8601FormatStyle().parse("2026-12-29T12:00:00Z")
        #expect(BirthdayRules.accepts("", today: today))
        #expect(BirthdayRules.accepts("2025-12-29", today: today))
        #expect(!BirthdayRules.accepts("2025-12-30", today: today))
        #expect(!BirthdayRules.accepts("2001-02-29", today: today))
        #expect(BirthdayRules.accepts("1905-12-30", today: today))
        #expect(!BirthdayRules.accepts("1905-12-29", today: today))
        var profile = BuddyProfile(displayName: "Соня")
        profile.birthDate = "9999-12-31"
        #expect(ProfileStep.personal.error(in: profile) != nil)
    }

    @Test
    func profileUsesServerLengthLimits() {
        var profile = BuddyProfile()
        profile.displayName = String(repeating: "😀", count: 51)
        #expect(ProfileStep.personal.error(in: profile) != nil)
        profile.institution = "ВШЭ"
        profile.jobTitle = String(repeating: "а", count: 201)
        #expect(ProfileStep.education.error(in: profile) != nil)
        profile.achievements = (1...31).map(String.init)
        #expect(ProfileStep.achievements.error(in: profile) != nil)
        profile.about = String(repeating: "я", count: 2001)
        #expect(ProfileStep.about.error(in: profile) != nil)
    }
}

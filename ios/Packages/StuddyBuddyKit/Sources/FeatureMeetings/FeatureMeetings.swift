import Domain
import Foundation

public enum MeetingsRoute: FeatureRoute {
    case calendar
    case details(UUID)
}

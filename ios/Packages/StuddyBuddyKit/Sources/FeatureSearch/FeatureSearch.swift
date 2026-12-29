import Domain
import Foundation

public enum SearchRoute: FeatureRoute {
    case filters
    case results
    case profile(UUID)
}

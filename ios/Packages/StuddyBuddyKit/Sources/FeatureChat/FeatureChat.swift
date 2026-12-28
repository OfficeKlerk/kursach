import Domain
import Foundation

public enum ChatRoute: FeatureRoute {
    case inbox
    case conversation(UUID)
}

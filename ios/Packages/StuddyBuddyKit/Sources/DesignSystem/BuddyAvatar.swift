import Domain
import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

public struct BuddyAvatar: View {
    private let service: any BuddyService
    private let profile: BuddyProfile
    private let size: CGFloat
    @State private var portrait: Image?
    @State private var loadedID: UUID?

    public init(service: any BuddyService, profile: BuddyProfile, size: CGFloat) {
        self.service = service
        self.profile = profile
        self.size = size
    }

    public var body: some View {
        ZStack {
            if let portrait, loadedID == profile.photoID {
                portrait.resizable().scaledToFill()
            } else {
                Circle().fill(BuddyStyle.pink.opacity(0.13))
                Text(profile.displayName.prefix(1).uppercased())
                    .font(BuddyStyle.title(size * 0.39))
                    .foregroundStyle(BuddyStyle.pink)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(BuddyStyle.pink, lineWidth: 1.5))
        .accessibilityHidden(true)
        .task(id: profile.photoID) {
            portrait = nil
            guard let file = profile.photoID,
                  let data = try? await service.photo(id: file), !Task.isCancelled else { return }
            loadedID = file
            #if canImport(UIKit)
            if let image = UIImage(data: data) { portrait = Image(uiImage: image) }
            #else
            if let image = NSImage(data: data) { portrait = Image(nsImage: image) }
            #endif
        }
    }
}

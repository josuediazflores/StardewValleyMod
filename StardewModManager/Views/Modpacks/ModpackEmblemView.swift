import SwiftUI

extension ModpackEmblem {
    var displayName: String {
        switch self {
        case .strawberry: L.s("modpack_emblem_strawberry")
        case .chicken: L.s("modpack_emblem_chicken")
        case .wateringCan: L.s("modpack_emblem_watering_can")
        }
    }

    private static let artwork: [ModpackEmblem: NSImage] = {
        var artwork: [ModpackEmblem: NSImage] = [:]
        for emblem in allCases {
            if let url = Bundle.appBundle.url(forResource: "Profile-\(emblem.rawValue)", withExtension: "png"),
               let image = NSImage(contentsOf: url) {
                artwork[emblem] = image
            }
        }
        return artwork
    }()

    var image: Image {
        guard let sprite = Self.artwork[self] else { return Image(systemName: "seal") }
        return Image(nsImage: sprite).renderingMode(.original)
    }
}

struct ModpackEmblemView: View {
    let emblem: ModpackEmblem
    var size: CGFloat = 32

    var body: some View {
        emblem.image
            .resizable()
            .interpolation(.none)
            .scaledToFit()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

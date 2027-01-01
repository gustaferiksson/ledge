import QuickLookThumbnailing
import SwiftUI

struct FileThumbnail: View {
    let url: URL
    let size: CGSize
    @State private var thumbnail: NSImage?
    @Environment(\.displayScale) private var displayScale

    var body: some View {
        Image(nsImage: thumbnail ?? NSWorkspace.shared.icon(forFile: url.path))
            .resizable()
            .scaledToFit()
            .clipShape(.rect(cornerRadius: thumbnail == nil ? 0 : 4))
            .frame(width: size.width, height: size.height)
            .task(id: "\(url) \(size)") {
                thumbnail = nil
                let request = QLThumbnailGenerator.Request(fileAt: url, size: size, scale: displayScale, representationTypes: .thumbnail)
                let image = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).nsImage
                if !Task.isCancelled { thumbnail = image }
            }
    }
}

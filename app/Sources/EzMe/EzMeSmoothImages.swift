// Smoothness: pictures from files are made small off the main thread and kept in the shared thumbnail cache.
// Several lists, grids and forms used to decode the full picture inside the view itself, on every redraw, so typing in a
// form or scrolling a list of contacts stuttered while the same photo was opened again and again.
import SwiftUI
import AppKit

/// A picture from a file, shown at a small size. Until it is ready (or if the file is not a picture) the placeholder shows.
struct KDFileImage<Placeholder: View>: View {
    let path: String
    var maxPixel: CGFloat = 240
    var fill = true
    @ViewBuilder var placeholder: () -> Placeholder
    @State private var image: NSImage?

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: fill ? .fill : .fit)
                    .transition(.opacity)
            } else {
                placeholder()
            }
        }
        .animation(.easeOut(duration: 0.15), value: image != nil)
        .task(id: path) {
            image = path.isEmpty ? nil : await LibraryThumbs.picture(path, maxPixel: maxPixel)
        }
    }
}

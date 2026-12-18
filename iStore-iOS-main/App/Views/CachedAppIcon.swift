import SwiftUI
import UIKit
import ImageIO
import UniformTypeIdentifiers

@MainActor
private final class AppIconMemoryCache {
    static let shared = AppIconMemoryCache()

    private let cache = NSCache<NSURL, UIImage>()

    private init() {
        // Icons are decorative list content. Keep a firm memory ceiling so a
        // large source catalog cannot gradually pressure the app into a crash.
        cache.countLimit = 160
        cache.totalCostLimit = 20 * 1_024 * 1_024
    }

    func image(for url: URL) -> UIImage? {
        cache.object(forKey: url as NSURL)
    }

    func insert(_ image: UIImage, for url: URL) {
        let width = image.cgImage?.width ?? Int(image.size.width)
        let height = image.cgImage?.height ?? Int(image.size.height)
        let byteCost = max(width * height * 4, 1)
        cache.setObject(image, forKey: url as NSURL, cost: byteCost)
    }
}

private actor AppIconDataLoader {
    static let shared = AppIconDataLoader()

    private var inFlight: [URL: Task<Data?, Never>] = [:]
    private let maximumResponseBytes = 6 * 1_024 * 1_024

    func data(for url: URL) async -> Data? {
        if let existing = inFlight[url] {
            return await existing.value
        }

        let responseByteLimit = maximumResponseBytes
        let task: Task<Data?, Never> = Task.detached(priority: .utility) { () -> Data? in
            var request = URLRequest(url: url)
            request.cachePolicy = .returnCacheDataElseLoad
            request.timeoutInterval = 12
            request.httpShouldHandleCookies = false

            guard let (bytes, response) = try? await URLSession.shared.bytes(for: request),
                  let httpResponse = response as? HTTPURLResponse,
                  (200..<300).contains(httpResponse.statusCode),
                  httpResponse.expectedContentLength <= Int64(responseByteLimit) || httpResponse.expectedContentLength == -1 else {
                return nil
            }

            var data = Data()
            data.reserveCapacity(Int(min(max(httpResponse.expectedContentLength, 0), Int64(responseByteLimit))))

            do {
                for try await byte in bytes {
                    guard data.count < responseByteLimit else { return nil }
                    data.append(byte)
                }
            } catch {
                return nil
            }

            return data.isEmpty ? nil : data
        }

        inFlight[url] = task
        let result = await task.value
        inFlight[url] = nil
        return result
    }
}

private enum AppIconThumbnail {
    static func data(from sourceData: Data, maximumPixelSize: Int) -> Data? {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(sourceData as CFData, sourceOptions) else {
            return nil
        }

        let thumbnailOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maximumPixelSize
        ]
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions as CFDictionary) else {
            return nil
        }

        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            output,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            return nil
        }

        CGImageDestinationAddImage(destination, thumbnail, nil)
        return CGImageDestinationFinalize(destination) ? output as Data : nil
    }
}

struct CachedAppIcon: View {
    let url: URL?
    let size: CGFloat
    let cornerRadius: CGFloat

    @Environment(\.forgeTheme) private var T
    @State private var image: UIImage?

    init(url: URL?, size: CGFloat = 44, cornerRadius: CGFloat = 11) {
        self.url = url
        self.size = size
        self.cornerRadius = cornerRadius
    }

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                // No icon (missing URL or failed download): show the standard
                // iOS "blank app icon" grid placeholder.
                AppIconGridPlaceholder()
            }
        }
        .frame(width: size, height: size)
        .background(T.isDark ? Color.white.opacity(0.055) : Color.black.opacity(0.05), in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(T.isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.08), lineWidth: 0.6)
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .task(id: url) {
            await load()
        }
    }

    private func load() async {
        guard let url else {
            image = nil
            return
        }

        if let cached = AppIconMemoryCache.shared.image(for: url) {
            image = cached
            return
        }

        guard !Task.isCancelled,
              let sourceData = await AppIconDataLoader.shared.data(for: url) else {
            return
        }

        // Large source artwork is downsampled off the main actor. UIKit then
        // decodes only a 96 px asset for the 44 pt list cell.
        let thumbnailData = await Task.detached(priority: .utility) {
            AppIconThumbnail.data(from: sourceData, maximumPixelSize: 96)
        }.value

        guard !Task.isCancelled,
              let thumbnailData,
              let decoded = UIImage(data: thumbnailData) else {
            return
        }

        AppIconMemoryCache.shared.insert(decoded, for: url)
        image = decoded
    }
}


/// The standard iOS blank-app-icon placeholder: a light gray gradient tile
/// with the icon design grid (square grid, two circles and two diagonals).
/// It fills whatever size it is given, so the caller's corner radius applies.
struct AppIconGridPlaceholder: View {
    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                LinearGradient(
                    colors: [Color(white: 0.97), Color(white: 0.80)],
                    startPoint: .top, endPoint: .bottom)

                Canvas { context, size in
                    let w = size.width, h = size.height
                    let line = Color(white: 0.58).opacity(0.75)
                    let lineWidth = max(min(w, h) * 0.014, 0.5)
                    var path = Path()

                    // Square grid: 3 vertical + 3 horizontal lines.
                    for f in [0.25, 0.5, 0.75] as [CGFloat] {
                        path.move(to: CGPoint(x: w * f, y: 0))
                        path.addLine(to: CGPoint(x: w * f, y: h))
                        path.move(to: CGPoint(x: 0, y: h * f))
                        path.addLine(to: CGPoint(x: w, y: h * f))
                    }
                    // Two diagonals.
                    path.move(to: .zero)
                    path.addLine(to: CGPoint(x: w, y: h))
                    path.move(to: CGPoint(x: w, y: 0))
                    path.addLine(to: CGPoint(x: 0, y: h))

                    // Outer and inner circles.
                    let center = CGPoint(x: w / 2, y: h / 2)
                    for f in [0.36, 0.24] as [CGFloat] {
                        let r = min(w, h) * f
                        path.addEllipse(in: CGRect(x: center.x - r, y: center.y - r,
                                                   width: r * 2, height: r * 2))
                    }

                    context.stroke(path, with: .color(line), lineWidth: lineWidth)
                }
                .frame(width: w, height: h)
            }
        }
        .accessibilityHidden(true)
    }
}

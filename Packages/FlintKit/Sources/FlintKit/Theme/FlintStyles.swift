import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

// MARK: - Responsive Press Style

/// Instant pointer-down tactile feedback readable even in screen recordings, respecting Reduce Motion.
public struct FlintPressButtonStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.965

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme

    public init(pressedScale: CGFloat = 0.965) {
        self.pressedScale = pressedScale
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? pressedScale : 1.0)
            .opacity(configuration.isPressed ? 0.82 : 1.0)
            .brightness(configuration.isPressed ? (colorScheme == .dark ? 0.055 : -0.035) : 0)
            .animation(reduceMotion ? .easeOut(duration: 0.08) : .easeOut(duration: 0.10), value: configuration.isPressed)
    }
}

// MARK: - Apple Card Surface

struct FlintCardModifier: ViewModifier {
    var selected: Bool = false
    var radius: CGFloat = FlintTheme.Radius.card
    var padding: CGFloat = FlintTheme.Spacing.md

    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .padding(padding)
            .background {
                ZStack {
                    FlintTheme.surface
                    if selected {
                        FlintTheme.accentWash
                    }
                }
                .clipShape(shape)
            }
            .overlay {
                shape.strokeBorder(
                    selected ? FlintTheme.accent : FlintTheme.separator.opacity(colorScheme == .dark ? 0.55 : 0.35),
                    lineWidth: selected ? 1.5 : 0.5
                )
            }
            .shadow(
                color: colorScheme == .dark ? .clear : Color.black.opacity(selected ? 0.065 : 0.03),
                radius: selected ? 6 : 3,
                x: 0,
                y: selected ? 2 : 1
            )
    }
}

extension View {
    func flintCard(
        selected: Bool = false,
        radius: CGFloat = FlintTheme.Radius.card,
        padding: CGFloat = FlintTheme.Spacing.md
    ) -> some View {
        modifier(FlintCardModifier(selected: selected, radius: radius, padding: padding))
    }
}

// MARK: - Streaming Reveal

/// Calm in-place reveal for streamed components: 6pt rise + fade, optional 80ms stagger, never scale(0).
struct FlintStreamingRevealModifier: ViewModifier {
    var staggerIndex: Int = 0
    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(appeared ? 1 : 0)
            .offset(y: (appeared || reduceMotion) ? 0 : 6)
            .onAppear {
                if reduceMotion {
                    withAnimation(.easeOut(duration: 0.15)) {
                        appeared = true
                    }
                } else {
                    let delay = Double(min(max(0, staggerIndex), 6)) * 0.08
                    withAnimation(.easeOut(duration: 0.22).delay(delay)) {
                        appeared = true
                    }
                }
            }
    }
}

extension View {
    func flintStreamingReveal(staggerIndex: Int = 0) -> some View {
        modifier(FlintStreamingRevealModifier(staggerIndex: staggerIndex))
    }
}

// MARK: - Memory-Safe Cached Thumbnail

/// Lightweight in-memory image cache capped for the ~70MB iOS keyboard extension limit.
@MainActor
final class FlintImageCache {
    static let shared = FlintImageCache()

    #if canImport(UIKit)
    private let cache: NSCache<NSURL, UIImage> = {
        let c = NSCache<NSURL, UIImage>()
        c.countLimit = 24
        c.totalCostLimit = 6 * 1024 * 1024 // 6 MB cap
        return c
    }()

    func image(for url: URL) -> UIImage? { cache.object(forKey: url as NSURL) }
    func insert(_ image: UIImage, for url: URL) {
        let cost = Int(image.size.width * image.size.height * image.scale * image.scale * 4)
        cache.setObject(image, forKey: url as NSURL, cost: cost)
    }
    #elseif canImport(AppKit)
    private let cache: NSCache<NSURL, NSImage> = {
        let c = NSCache<NSURL, NSImage>()
        c.countLimit = 24
        return c
    }()

    func image(for url: URL) -> NSImage? { cache.object(forKey: url as NSURL) }
    func insert(_ image: NSImage, for url: URL) { cache.setObject(image, forKey: url as NSURL) }
    #endif
}

/// Compact, memory-safe remote thumbnail with calm system placeholder and fallback glyph.
struct FlintThumbnail: View {
    let urlString: String?
    let fallbackSymbol: String
    let width: CGFloat
    let height: CGFloat
    var cornerRadius: CGFloat = 10

    #if canImport(UIKit)
    @State private var loadedImage: UIImage?
    #elseif canImport(AppKit)
    @State private var loadedImage: NSImage?
    #endif
    @State private var failed = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        ZStack {
            FlintTheme.surfaceSecondary
            #if canImport(UIKit)
            if let loadedImage {
                Image(uiImage: loadedImage)
                    .resizable()
                    .scaledToFill()
                    .transition(.opacity.animation(FlintTheme.Motion.subtle))
            } else {
                placeholder
            }
            #elseif canImport(AppKit)
            if let loadedImage {
                Image(nsImage: loadedImage)
                    .resizable()
                    .scaledToFill()
                    .transition(.opacity.animation(FlintTheme.Motion.subtle))
            } else {
                placeholder
            }
            #endif
        }
        .frame(width: width, height: height)
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(FlintTheme.separator.opacity(0.25), lineWidth: 0.5)
        }
        .task(id: urlString) {
            await loadIfNeeded()
        }
    }

    private var placeholder: some View {
        Image(systemName: fallbackSymbol)
            .font(.system(size: min(width, height) * 0.30, weight: .medium))
            .foregroundStyle(FlintTheme.labelTertiary)
    }

    private func loadIfNeeded() async {
        guard let raw = urlString?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty,
              let url = URL(string: raw),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http"
        else {
            failed = true
            return
        }

        if let cached = FlintImageCache.shared.image(for: url) {
            loadedImage = cached
            return
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.cachePolicy = .returnCacheDataElseLoad

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                  data.count <= 2 * 1024 * 1024 // refuse huge payloads in keyboard extension
            else {
                failed = true
                return
            }
            #if canImport(UIKit)
            if let img = downsampleUIImage(data: data, maxDimension: max(width, height) * 3) {
                FlintImageCache.shared.insert(img, for: url)
                loadedImage = img
            } else {
                failed = true
            }
            #elseif canImport(AppKit)
            if let img = NSImage(data: data) {
                FlintImageCache.shared.insert(img, for: url)
                loadedImage = img
            } else {
                failed = true
            }
            #endif
        } catch {
            failed = true
        }
    }

    #if canImport(UIKit)
    private nonisolated func downsampleUIImage(data: Data, maxDimension: CGFloat) -> UIImage? {
        guard let image = UIImage(data: data) else { return nil }
        let maxSide = max(image.size.width, image.size.height)
        guard maxSide > maxDimension, maxSide > 0 else { return image }
        let scale = maxDimension / maxSide
        let newSize = CGSize(width: floor(image.size.width * scale), height: floor(image.size.height * scale))
        let renderer = UIGraphicsImageRenderer(size: newSize)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
    #endif
}

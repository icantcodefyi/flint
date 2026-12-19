import ImageIO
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
    private let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 24
        c.totalCostLimit = 6 * 1024 * 1024 // 6 MB cap
        return c
    }()

    func image(for key: String) -> UIImage? { cache.object(forKey: key as NSString) }
    func insert(_ image: UIImage, for key: String) {
        let cost = max(1, Int(image.size.width * image.size.height * image.scale * image.scale * 4))
        cache.setObject(image, forKey: key as NSString, cost: cost)
    }
    #elseif canImport(AppKit)
    private let cache: NSCache<NSString, NSImage> = {
        let c = NSCache<NSString, NSImage>()
        c.countLimit = 24
        return c
    }()

    func image(for key: String) -> NSImage? { cache.object(forKey: key as NSString) }
    func insert(_ image: NSImage, for key: String) { cache.setObject(image, forKey: key as NSString) }
    #endif
}

/// Bounds concurrent off-main-actor ImageIO thumbnail decodes so keyboard extension memory stays low.
actor FlintImageDecodeLimiter {
    static let shared = FlintImageDecodeLimiter(maxConcurrent: 2)

    private let maxConcurrent: Int
    private var activeCount = 0
    private var waiters: [(id: UUID, continuation: CheckedContinuation<Void, Error>)] = []

    init(maxConcurrent: Int) {
        self.maxConcurrent = max(1, maxConcurrent)
    }

    func withPermit<T: Sendable>(_ operation: @Sendable () async throws -> T) async throws -> T {
        try await acquire()
        defer { release() }
        return try await operation()
    }

    private func acquire() async throws {
        try Task.checkCancellation()
        if activeCount < maxConcurrent {
            activeCount += 1
            return
        }
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                if Task.isCancelled {
                    continuation.resume(throwing: CancellationError())
                    return
                }
                waiters.append((id, continuation))
            }
        } onCancel: {
            Task { await self.cancelWaiter(id: id) }
        }
    }

    private func cancelWaiter(id: UUID) {
        guard let idx = waiters.firstIndex(where: { $0.id == id }) else { return }
        let waiter = waiters.remove(at: idx)
        waiter.continuation.resume(throwing: CancellationError())
    }

    private func release() {
        while !waiters.isEmpty {
            let next = waiters.removeFirst()
            next.continuation.resume()
            return
        }
        activeCount = max(0, activeCount - 1)
    }
}

/// Streaming download with a hard byte cap enforced as chunks arrive (never buffers unbounded payloads),
/// plus off-main-actor ImageIO downsampling at exact target pixel dimensions.
enum FlintRemoteImageLoader {
    static let maxBytes = 2 * 1024 * 1024

    enum LoadError: Error, Equatable {
        case invalidStatus
        case payloadTooLarge
        case decodeFailed
    }

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 8
        config.timeoutIntervalForResource = 12
        config.httpMaximumConnectionsPerHost = 3
        config.urlCache = nil
        return URLSession(configuration: config)
    }()

    /// Streams `request` with a strict byte cap checked on response headers AND every incoming chunk.
    static func fetchBoundedData(
        for request: URLRequest,
        maxBytes: Int = maxBytes,
        urlSession: URLSession? = nil
    ) async throws -> Data {
        try Task.checkCancellation()
        let activeSession = urlSession ?? session
        let (asyncBytes, response) = try await activeSession.bytes(for: request)
        defer { asyncBytes.task.cancel() }

        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw LoadError.invalidStatus
        }
        if response.expectedContentLength > Int64(maxBytes) {
            throw LoadError.payloadTooLarge
        }

        let initialCapacity = response.expectedContentLength > 0
            ? min(Int(response.expectedContentLength), maxBytes)
            : 0
        var buffer = Data()
        if initialCapacity > 0 {
            buffer.reserveCapacity(initialCapacity)
        }

        var iterator = asyncBytes.makeAsyncIterator()
        while let byte = try await iterator.next() {
            try Task.checkCancellation()
            if buffer.count >= maxBytes {
                throw LoadError.payloadTooLarge
            }
            buffer.append(byte)
        }
        try Task.checkCancellation()
        return buffer
    }

    /// Downsamples image bytes off the main actor using ImageIO without decoding the full-resolution bitmap.
    static func downsampleCGImage(data: Data, maxPixelSize: Int) -> CGImage? {
        guard !data.isEmpty, maxPixelSize > 0 else { return nil }
        let sourceOptions: [CFString: Any] = [
            kCGImageSourceShouldCache: false,
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions as CFDictionary) else {
            return nil
        }
        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(1, maxPixelSize),
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary)
    }

    /// Runs ImageIO downsampling on a detached utility task bounded by `FlintImageDecodeLimiter`.
    static func decodeThumbnail(
        data: Data,
        maxPixelSize: Int,
        limiter: FlintImageDecodeLimiter = .shared
    ) async throws -> CGImage {
        try Task.checkCancellation()
        return try await limiter.withPermit {
            try Task.checkCancellation()
            return try await Task.detached(priority: .utility) {
                try Task.checkCancellation()
                guard let cgImage = downsampleCGImage(data: data, maxPixelSize: maxPixelSize) else {
                    throw LoadError.decodeFailed
                }
                try Task.checkCancellation()
                return cgImage
            }.value
        }
    }
}

/// Compact, memory-safe remote thumbnail with calm system placeholder and fallback glyph.
struct FlintThumbnail: View {
    let urlString: String?
    let fallbackSymbol: String
    let width: CGFloat
    let height: CGFloat
    var cornerRadius: CGFloat = 10

    @Environment(\.displayScale) private var displayScale

    #if canImport(UIKit)
    @State private var loadedImage: UIImage?
    #elseif canImport(AppKit)
    @State private var loadedImage: NSImage?
    #endif
    @State private var failed = false

    private var targetPixelSize: Int {
        max(1, Int(ceil(max(width, height) * max(1, displayScale))))
    }

    private var taskKey: String {
        "\(urlString ?? "")|\(targetPixelSize)"
    }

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
        .task(id: taskKey) {
            await loadIfNeeded()
        }
    }

    private var placeholder: some View {
        Image(systemName: fallbackSymbol)
            .font(.system(size: min(width, height) * 0.30, weight: .medium))
            .foregroundStyle(FlintTheme.labelTertiary)
    }

    private func loadIfNeeded() async {
        // Always reset stale image and error state when the URL or target size changes.
        loadedImage = nil
        failed = false

        let requestedURLString = urlString
        let pixelSize = targetPixelSize
        let scale = max(1, displayScale)

        guard let raw = requestedURLString?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty,
              let url = URL(string: raw),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http"
        else {
            failed = true
            return
        }

        let cacheKey = "\(url.absoluteString)#\(pixelSize)"
        if let cached = FlintImageCache.shared.image(for: cacheKey) {
            guard !Task.isCancelled, urlString == requestedURLString else { return }
            loadedImage = cached
            return
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 8

        do {
            let data = try await FlintRemoteImageLoader.fetchBoundedData(for: request)
            guard !Task.isCancelled, urlString == requestedURLString else { return }

            let cgImage = try await FlintRemoteImageLoader.decodeThumbnail(
                data: data,
                maxPixelSize: pixelSize
            )
            guard !Task.isCancelled, urlString == requestedURLString else { return }

            #if canImport(UIKit)
            let image = UIImage(cgImage: cgImage, scale: scale, orientation: .up)
            #elseif canImport(AppKit)
            let image = NSImage(
                cgImage: cgImage,
                size: NSSize(
                    width: CGFloat(cgImage.width) / scale,
                    height: CGFloat(cgImage.height) / scale
                )
            )
            #endif
            FlintImageCache.shared.insert(image, for: cacheKey)
            loadedImage = image
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled, urlString == requestedURLString else { return }
            failed = true
        }
    }
}

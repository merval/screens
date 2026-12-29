import AppKit
import CoreImage
import Lottie
import SwiftUI

/// Lottie's public CALayer renderer (https://github.com/airbnb/lottie-ios).
/// Frames are rasterized at a shared time so ImageRenderer, NDI, DeckLink and
/// windows all receive the animation, rather than a native-view placeholder.
@MainActor
final class ThemeLottieFrames {
    static let shared = ThemeLottieFrames()
    private struct Entry { var animation: LottieAnimation; var layer: LottieAnimationLayer }
    private var entries: [String: Entry] = [:]
    private var failed = Set<String>()

    func image(_ media: MediaRef, time: Double?, size: CGSize) -> CGImage? {
        guard size.width > 0, size.height > 0, size.width.isFinite, size.height.isFinite else { return nil }
        if entries[media.path] == nil, !failed.contains(media.path) {
            guard let animation = LottieAnimation.filepath(media.path) else { failed.insert(media.path); return nil }
            let layer = LottieAnimationLayer(animation: animation, imageProvider: ThemeAnimationImages(folder: media.url.deletingLastPathComponent()),
                                            configuration: LottieConfiguration(renderingEngine: .mainThread))
            if entries.count > 32 { entries.removeAll() }
            entries[media.path] = Entry(animation: animation, layer: layer)
        }
        guard let entry = entries[media.path] else { return nil }
        let animation = entry.animation, layer = entry.layer
        guard animation.bounds.width > 0, animation.bounds.height > 0, animation.framerate > 0 else { return nil }
        let duration = max(0.001, animation.duration)
        let seconds = time.map { max(0, $0 * (media.adjust?.speed ?? 1)) } ?? duration * 0.5
        let at = media.loop ? seconds.truncatingRemainder(dividingBy: duration) : min(seconds, max(0, duration - 1 / animation.framerate))
        CATransaction.begin(); CATransaction.setDisableActions(true)
        layer.currentFrame = animation.startFrame + at * animation.framerate
        layer.forceDisplayUpdate()
        CATransaction.commit()
        let scale = min(2, 2048 / max(size.width, size.height))
        let width = max(1, Int((size.width * scale).rounded())), height = max(1, Int((size.height * scale).rounded()))
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.scaleBy(x: CGFloat(width) / animation.bounds.width, y: CGFloat(height) / animation.bounds.height)
        layer.render(in: context)
        guard let cg = context.makeImage() else { return nil }
        if let adjust = media.adjust, !(adjust.colorSwaps ?? []).isEmpty {
            let image = MediaFilter.apply(CIImage(cgImage: cg), adjust, into: CGSize(width: width, height: height))
            return MediaFilter.context.createCGImage(image, from: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return cg
    }
}

/// Animation JSON cannot grant access to paths outside its imported asset folder.
private final class ThemeAnimationImages: AnimationImageProvider {
    let folder: URL
    private var cache: [String: CGImage] = [:]
    init(folder: URL) { self.folder = folder }
    func imageForAsset(asset: ImageAsset) -> CGImage? {
        if let image = cache[asset.id] { return image }
        if asset.name.hasPrefix("data:image/"), let comma = asset.name.firstIndex(of: ","), asset.name.count < 16 * 1024 * 1024,
           let data = Data(base64Encoded: String(asset.name[asset.name.index(after: comma)...])),
           let image = NSImage(data: data)?.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            cache[asset.id] = image; return image
        }
        let path = folder.appendingPathComponent(asset.directory).appendingPathComponent(asset.name).resolvingSymlinksInPath().standardizedFileURL
        guard path.path.hasPrefix(folder.resolvingSymlinksInPath().standardizedFileURL.path + "/") else { return nil }
        let image = NSImage(contentsOf: path)?.cgImage(forProposedRect: nil, context: nil, hints: nil)
        cache[asset.id] = image
        return image
    }
    func contentsGravity(for asset: ImageAsset) -> CALayerContentsGravity { .resize }
}

struct ThemeLottieView: View {
    var media: MediaRef
    var size: CGSize
    var live: Bool
    @Environment(\.buildStart) private var start
    @Environment(\.buildNow) private var frame

    var body: some View {
        if let frame { picture(frame) }
        else if live || start != nil { TimelineView(.animation(minimumInterval: 1 / 30)) { picture($0.date) } }
        else { picture(nil) }
    }
    @ViewBuilder private func picture(_ now: Date?) -> some View {
        let time = now.map { max(0, $0.timeIntervalSince(start ?? Date(timeIntervalSinceReferenceDate: 0))) }
        if let image = ThemeLottieFrames.shared.image(media, time: time, size: size) {
            Image(decorative: image, scale: 1).resizable().frame(width: size.width, height: size.height)
        }
    }
}

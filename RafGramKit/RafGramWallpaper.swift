// RafGram — real on-device wallpapers: photo, colors, gradients,
// blur + dim controls, global and per-chat, with readability guard.

import UIKit
import CoreImage

public struct RafGramWallpaperPrefs: Codable, Equatable {
    public var kind: String = "none"       // none | color | gradient | photo
    public var colorHex: String = "0E4D3A" // deep palm green
    public var gradientHex2: String = "C45A2C" // fired clay
    public var photoFileName: String?
    public var blur: Double = 0            // 0...1
    public var dim: Double = 0.25          // 0...0.8, keeps text readable
    public init() {}
}

/// Wallpaper prefs/image cache: signature() is asked on every chat
/// background update; decoding JSON and re-rendering blur each time
/// was pure scroll jank. Invalidated only by setWallpaper.
private final class RafGramWallpaperCache {
    static let shared = RafGramWallpaperCache()
    let lock = NSLock()
    var prefs: [String: RafGramWallpaperPrefs] = [:]
    var images: [String: UIImage] = [:]
}

public extension RafGramStore {
    private func wallpaperKey(peerId: Int64?) -> String {
        peerId.map { "rafgram.wallpaper.peer.\($0)" } ?? "rafgram.wallpaper.global"
    }

    func wallpaper(peerId: Int64? = nil) -> RafGramWallpaperPrefs {
        let cache = RafGramWallpaperCache.shared
        let cacheKey = wallpaperKey(peerId: peerId)
        cache.lock.lock()
        if let cached = cache.prefs[cacheKey] { cache.lock.unlock(); return cached }
        cache.lock.unlock()
        let resolved = wallpaperUncached(peerId: peerId)
        cache.lock.lock(); cache.prefs[cacheKey] = resolved; cache.lock.unlock()
        return resolved
    }

    private func wallpaperUncached(peerId: Int64?) -> RafGramWallpaperPrefs {
        if let peerId = peerId,
           let data = RafGramDefaults.shared.data(forKey: wallpaperKey(peerId: peerId)),
           let prefs = try? JSONDecoder().decode(RafGramWallpaperPrefs.self, from: data) {
            return prefs
        }
        guard let data = RafGramDefaults.shared.data(forKey: wallpaperKey(peerId: nil)),
              let prefs = try? JSONDecoder().decode(RafGramWallpaperPrefs.self, from: data) else {
            return RafGramWallpaperPrefs()
        }
        return prefs
    }

    func setWallpaper(_ prefs: RafGramWallpaperPrefs, peerId: Int64? = nil) {
        let cache = RafGramWallpaperCache.shared
        cache.lock.lock()
        cache.prefs[wallpaperKey(peerId: peerId)] = prefs
        cache.images.removeAll()
        cache.lock.unlock()
        if let data = try? JSONEncoder().encode(prefs) {
            RafGramDefaults.shared.set(data, forKey: wallpaperKey(peerId: peerId))
        }
        RafGramNotify.post(.rafGramFlagsChanged)
    }

    /// Rendered background image honoring blur + dim; nil for "none".
    func wallpaperImage(peerId: Int64? = nil, size: CGSize) -> UIImage? {
        let prefs = wallpaper(peerId: peerId)
        let cache = RafGramWallpaperCache.shared
        let imageKey = "\(peerId ?? 0)|\(prefs.kind)|\(prefs.colorHex)|\(prefs.gradientHex2)|\(prefs.photoFileName ?? "")|\(prefs.blur)|\(prefs.dim)|\(Int(size.width))x\(Int(size.height))"
        cache.lock.lock()
        if let cached = cache.images[imageKey] { cache.lock.unlock(); return cached }
        cache.lock.unlock()
        let rendered = wallpaperImageUncached(prefs: prefs, size: size)
        if let rendered {
            cache.lock.lock()
            if cache.images.count > 4 { cache.images.removeAll() }
            cache.images[imageKey] = rendered
            cache.lock.unlock()
        }
        return rendered
    }

    private func wallpaperImageUncached(prefs: RafGramWallpaperPrefs, size: CGSize) -> UIImage? {
        guard prefs.kind != "none", size.width > 0, size.height > 0 else { return nil }
        let renderer = UIGraphicsImageRenderer(size: size)
        let base = renderer.image { ctx in
            switch prefs.kind {
            case "photo":
                if let name = prefs.photoFileName,
                   let data = try? Data(contentsOf: wallpaperPhotoURL(name)),
                   let photo = UIImage(data: data) {
                    let scale = max(size.width / photo.size.width, size.height / photo.size.height)
                    let w = photo.size.width * scale, h = photo.size.height * scale
                    photo.draw(in: CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h))
                } else {
                    UIColor(hex: prefs.colorHex).setFill()
                    ctx.fill(CGRect(origin: .zero, size: size))
                }
            case "gradient":
                let colors = [UIColor(hex: prefs.colorHex).cgColor,
                              UIColor(hex: prefs.gradientHex2).cgColor] as CFArray
                if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                             colors: colors, locations: [0, 1]) {
                    ctx.cgContext.drawLinearGradient(gradient, start: .zero,
                                                     end: CGPoint(x: size.width, y: size.height), options: [])
                }
            default:
                UIColor(hex: prefs.colorHex).setFill()
                ctx.fill(CGRect(origin: .zero, size: size))
            }
            // Readability guard: dim is never fully off for photos.
            let dim = prefs.kind == "photo" ? max(0.15, prefs.dim) : prefs.dim
            UIColor.black.withAlphaComponent(CGFloat(min(0.8, dim))).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
        }
        guard prefs.blur > 0.01, let ci = CIImage(image: base) else { return base }
        let filter = CIFilter(name: "CIGaussianBlur")
        filter?.setValue(ci.clampedToExtent(), forKey: kCIInputImageKey)
        filter?.setValue(prefs.blur * 24, forKey: kCIInputRadiusKey)
        guard let out = filter?.outputImage?.cropped(to: ci.extent),
              let cg = CIContext().createCGImage(out, from: ci.extent) else { return base }
        return UIImage(cgImage: cg)
    }

    func wallpaperPhotoURL(_ name: String) -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("RafGramWallpapers", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent(name)
    }

    @discardableResult
    func saveWallpaperPhoto(_ image: UIImage) -> String? {
        guard let data = image.jpegData(compressionQuality: 0.9) else { return nil }
        let name = "wp-\(Int(Date().timeIntervalSince1970)).jpg"
        do { try data.write(to: wallpaperPhotoURL(name), options: [.atomic, .completeFileProtection]); return name }
        catch { return nil }
    }
}

public extension UIColor {
    convenience init(hex: String) {
        var value: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&value)
        self.init(red: CGFloat((value >> 16) & 0xFF) / 255,
                  green: CGFloat((value >> 8) & 0xFF) / 255,
                  blue: CGFloat(value & 0xFF) / 255, alpha: 1)
    }
}

import AppKit
import AVFoundation
import ImageIO
import Vision

enum Thumbnails {
    private static let cache = NSCache<NSURL, NSImage>()
    private static let queue = DispatchQueue(label: "fr.corde.thumbnails", qos: .userInitiated)

    static func cached(_ url: URL) -> NSImage? {
        cache.object(forKey: url as NSURL)
    }

    static func load(_ url: URL, video: Bool, completion: @escaping (NSImage?) -> Void) {
        if let image = cached(url) {
            completion(image)
            return
        }
        queue.async {
            let cg = video ? videoFrame(url) : imageThumbnail(url)
            DispatchQueue.main.async {
                guard let cg else { return completion(nil) }
                let image = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
                cache.setObject(image, forKey: url as NSURL)
                completion(image)
            }
        }
    }

    static func forget(_ url: URL) {
        cache.removeObject(forKey: url as NSURL)
    }

    private static func imageThumbnail(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 480
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    private static func videoFrame(_ url: URL) -> CGImage? {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 480, height: 480)
        return try? generator.copyCGImage(at: CMTime(seconds: 0.1, preferredTimescale: 600), actualTime: nil)
    }
}

enum TextReader {
    private static let queue = DispatchQueue(label: "fr.corde.ocr", qos: .utility)

    static func read(_ url: URL, completion: @escaping (String) -> Void) {
        queue.async {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return }
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.recognitionLanguages = ["fr-FR", "en-US"]
            try? VNImageRequestHandler(cgImage: image).perform([request])
            let text = (request.results ?? [])
                .compactMap { $0.topCandidates(1).first?.string }
                .joined(separator: "\n")
            guard !text.isEmpty else { return }
            DispatchQueue.main.async { completion(text) }
        }
    }
}

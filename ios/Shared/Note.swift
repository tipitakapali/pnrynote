import FirebaseFirestore
import Foundation
import UIKit

enum NoteSource: String, Codable, Hashable {
    case ios
    case iosShare = "ios-share"
    case web
}

struct Note: Identifiable, Codable, Hashable {
    @DocumentID var id: String?
    var text: String
    var urls: [String]
    var linkTitle: String?
    var tags: [String]
    var imageUrls: [String]
    var isPinned: Bool
    var createdAt: Date
    var updatedAt: Date
    var source: NoteSource

    init(
        id: String? = nil,
        text: String,
        urls: [String] = [],
        linkTitle: String? = nil,
        tags: [String] = [],
        imageUrls: [String] = [],
        isPinned: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        source: NoteSource = .ios
    ) {
        self.id = id
        self.text = text
        self.urls = urls
        self.linkTitle = linkTitle
        self.tags = tags
        self.imageUrls = imageUrls
        self.isPinned = isPinned
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.source = source
    }
}

enum NoteParser {
    private static let tagRegex: NSRegularExpression? = {
        let pattern = #"(?:^|[\s(])#([a-zA-Z0-9_\u00C0-\u024F\u0E00-\u0E7F-]{1,40})"#
        return try? NSRegularExpression(pattern: pattern, options: [])
    }()

    static func extractURLs(from text: String) -> [String] {
        guard !text.isEmpty,
              let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        else {
            return []
        }

        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        var seen = Set<String>()
        var result: [String] = []

        detector.enumerateMatches(in: text, options: [], range: range) { match, _, _ in
            guard let url = match?.url,
                  let scheme = url.scheme?.lowercased(),
                  scheme == "http" || scheme == "https"
            else { return }

            let absolute = url.absoluteString
            if seen.insert(absolute).inserted {
                result.append(absolute)
            }
        }
        return result
    }

    static func extractTags(from text: String) -> [String] {
        guard !text.isEmpty, let regex = tagRegex else { return [] }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        var seen = Set<String>()
        var result: [String] = []

        regex.enumerateMatches(in: text, options: [], range: range) { match, _, _ in
            guard let match, match.numberOfRanges > 1,
                  let tagRange = Range(match.range(at: 1), in: text)
            else { return }

            let tag = String(text[tagRange]).lowercased()
            if seen.insert(tag).inserted {
                result.append(tag)
            }
        }
        return result
    }
}

enum ImageCompressor {
    private static let decodedCache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 80
        return cache
    }()

    static func compressToDataURL(_ image: UIImage) -> String? {
        let dimensions: [CGFloat] = [AppConstants.maxImageDimension, 768, 512]
        let qualities: [CGFloat] = [0.75, 0.60, 0.45, 0.35]
        var smallestData: Data?

        for maxDim in dimensions {
            let maxEdge = max(image.size.width, image.size.height)
            let targetImage: UIImage
            if maxEdge > maxDim, maxEdge > 0 {
                let scale = maxDim / maxEdge
                let newSize = CGSize(
                    width: max(1, (image.size.width * scale).rounded()),
                    height: max(1, (image.size.height * scale).rounded())
                )
                let format = UIGraphicsImageRendererFormat.default()
                format.scale = 1
                let renderer = UIGraphicsImageRenderer(size: newSize, format: format)
                targetImage = renderer.image { _ in
                    image.draw(in: CGRect(origin: .zero, size: newSize))
                }
            } else {
                targetImage = image
            }

            for quality in qualities {
                guard let data = targetImage.jpegData(compressionQuality: quality) else { continue }
                if smallestData == nil || data.count < smallestData!.count {
                    smallestData = data
                }
                if data.count <= AppConstants.maxImageRawBytes {
                    return "data:image/jpeg;base64,\(data.base64EncodedString())"
                }
            }
        }

        guard let fallback = smallestData else { return nil }
        return "data:image/jpeg;base64,\(fallback.base64EncodedString())"
    }

    static func decodeImage(from source: String) -> UIImage? {
        let key = source as NSString
        if let cached = decodedCache.object(forKey: key) {
            return cached
        }
        guard let commaIndex = source.firstIndex(of: ",") else { return nil }
        let base64 = String(source[source.index(after: commaIndex)...])
        guard let data = Data(base64Encoded: base64, options: .ignoreUnknownCharacters),
              let image = UIImage(data: data)
        else { return nil }
        decodedCache.setObject(image, forKey: key)
        return image
    }
}

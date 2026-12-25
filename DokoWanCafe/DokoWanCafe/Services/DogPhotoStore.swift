import ImageIO
import UIKit

/// うちの子の写真（1枚・端末内のファイルだけ。外へ送らない, 憲章 原則III）。
/// 元の写真は残さず、小さくした JPEG だけを保存する。撮影場所などの付帯情報は書き出さない。
@MainActor
final class DogPhotoStore: ObservableObject {
    nonisolated static let maxPixel = 480

    @Published private(set) var image: UIImage?
    private let fileURL: URL

    init(directory: URL? = nil) {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let folder = directory ?? base.appendingPathComponent("DokoWanCafe", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        fileURL = folder.appendingPathComponent("mydog.jpg")
        image = (try? Data(contentsOf: fileURL)).flatMap(UIImage.init(data:))
    }

    /// 選んだ写真を縮小して保存する。画像として読めない・書けないときは false（今の写真は変えない）
    @discardableResult
    func save(_ data: Data) -> Bool {
        guard let small = Self.downsample(data), let jpeg = small.jpegData(compressionQuality: 0.85),
              (try? jpeg.write(to: fileURL, options: .atomic)) != nil else { return false }
        image = small
        return true
    }

    func remove() {
        try? FileManager.default.removeItem(at: fileURL)
        image = nil
    }

    nonisolated static func downsample(_ data: Data) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixel,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map { UIImage(cgImage: $0) }
    }

}

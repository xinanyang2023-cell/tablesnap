import Foundation
import UIKit

struct CloudAIConfig {
    /// Set your deployed Cloudflare Worker URL here (e.g. "https://tablesnap-api.yourname.workers.dev/api/extract")
    static var endpointURLString: String {
        UserDefaults.standard.string(forKey: "tablesnap.aiEndpointURL") ?? ""
    }

    static var isAIEnabled: Bool {
        UserDefaults.standard.object(forKey: "tablesnap.aiEnabled") as? Bool ?? true
    }

    static var appToken: String {
        UserDefaults.standard.string(forKey: "tablesnap.aiAppToken") ?? ""
    }
}

private struct CloudAIRequestPayload: Encodable {
    let imageBase64: String
    let mode: String
    let locale: String
}

private struct CloudAIResponsePayload: Decodable {
    let title: String?
    let rows: [[String]]?
    let hasHeaderRow: Bool?
    let text: String?
}

final class CloudAIExtractionEngine {
    func extract(from image: UIImage, mode: ScanMode, endpointURL: URL, appToken: String) async throws -> ExtractionResult {
        let resized = Self.downscaleImage(image, maxDimension: 1600)
        guard let jpegData = resized.jpegData(compressionQuality: 0.78) else {
            throw ExtractionError.invalidImage
        }

        let payload = CloudAIRequestPayload(
            imageBase64: jpegData.base64EncodedString(),
            mode: mode.rawValue,
            locale: Locale.current.identifier
        )

        var request = URLRequest(url: endpointURL)
        request.httpMethod = "POST"
        request.timeoutInterval = 25
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !appToken.isEmpty {
            request.setValue("Bearer \(appToken)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONEncoder().encode(payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw ExtractionError.networkFailed("Cloud AI service unavailable.")
        }

        let decoded = try JSONDecoder().decode(CloudAIResponsePayload.self, from: data)
        let rows = (decoded.rows?.isEmpty == false) ? decoded.rows! : [["", ""]]
        let grid = TableGrid(hasHeaderRow: decoded.hasHeaderRow ?? true, rows: rows)
        let text = decoded.text ?? ExportService.tsvString(from: grid)
        let title = (decoded.title?.isEmpty == false) ? decoded.title! : (mode == .table ? "AI Table Scan" : "AI Text Scan")

        return ExtractionResult(
            title: title,
            mode: mode,
            engine: .cloudAI,
            grid: grid,
            text: text
        )
    }

    private static func downscaleImage(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxDimension else { return image }
        let scale = maxDimension / longest
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: newSize)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
}

/// Hybrid coordinator: uses Cloud AI when configured & enabled, seamlessly falls back to Apple Vision on-device.
final class HybridExtractionService {
    private let visionEngine = VisionExtractionEngine()
    private let cloudEngine = CloudAIExtractionEngine()

    func extract(from image: UIImage, mode: ScanMode) async throws -> ExtractionResult {
        if CloudAIConfig.isAIEnabled,
           let url = URL(string: CloudAIConfig.endpointURLString),
           url.scheme == "https" {
            do {
                return try await cloudEngine.extract(
                    from: image,
                    mode: mode,
                    endpointURL: url,
                    appToken: CloudAIConfig.appToken
                )
            } catch {
                // Graceful fallback to on-device Vision so scans never fail offline
                return try await visionEngine.extract(from: image, mode: mode)
            }
        }
        return try await visionEngine.extract(from: image, mode: mode)
    }
}

import Foundation

/// The photo identifier's downloadable files and model settings, as bundled in
/// `identifier-models.json` (written by `Tools/convert_identifier_models.py release`). Every
/// downloaded file is checked against the size and SHA-256 recorded here.
nonisolated struct IdentifierModelRelease: Codable, Sendable, Equatable {
    nonisolated struct File: Codable, Sendable, Equatable {
        let asset: String
        /// Where it goes under the install folder; package files keep their path inside the package.
        let path: String
        let bytes: Int64
        let sha256: String
    }

    nonisolated struct BioCLIP: Codable, Sendable, Equatable {
        let package: String
        let names: String
        let classes: String
        let embeddingSize: Int
        let logitScale: Float
        let resizeShorterEdge: Int
        let cropSize: Int
    }

    nonisolated struct Waikato: Codable, Sendable, Equatable {
        let package: String
        let classes: String
        let resizeShorterEdge: Int
        let cropSize: Int
    }

    let releaseURL: URL
    let files: [File]
    let bioclip: BioCLIP
    let waikato: Waikato

    var totalBytes: Int64 { files.reduce(0) { $0 + $1.bytes } }

    static func bundled(in bundle: Bundle = .main) throws(IdentifierModelError) -> IdentifierModelRelease {
        guard let url = bundle.url(forResource: "identifier-models", withExtension: "json") else {
            throw .releaseListMissing
        }
        do {
            return try JSONDecoder().decode(IdentifierModelRelease.self, from: Data(contentsOf: url))
        } catch {
            throw .releaseListUnreadable(description: String(describing: error))
        }
    }
}

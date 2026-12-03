import Accelerate
import Foundation

/// One row of a model's output, as listed in its `*-classes.json`.
nonisolated struct IdentifierClass: Codable, Sendable, Equatable {
    let name: String
    let folded: String
    let kingdom: IdentifierKingdom
    let taxa: [Int]
}

/// Turns a model's raw output into the ranked names the suggestion rules read, the way the
/// bake-off scored its photos: Float64 softmax over every row, the top 25 rows merged by folded
/// name (summing their probabilities), the best 5 names kept.
nonisolated enum IdentifierScoring {
    static let rowsMerged = 25
    static let namesKept = 5

    /// BioCLIP 2's logits: `scale` × (each name row · the image embedding), in Float32.
    static func bioclipLogits(embedding: [Float], names: [Float], scale: Float) -> [Float] {
        let rows = embedding.isEmpty ? 0 : names.count / embedding.count
        var logits = [Float](repeating: 0, count: rows)
        vDSP_mmul(names, 1, embedding, 1, &logits, 1, vDSP_Length(rows), 1, vDSP_Length(embedding.count))
        return vDSP.multiply(scale, logits)
    }

    static func softmax(_ logits: [Float]) -> [Double] {
        guard let largest = logits.max() else { return [] }
        let exponentials = logits.map { exp(Double($0 - largest)) }
        let total = exponentials.reduce(0, +)
        return exponentials.map { $0 / total }
    }

    static func topNames(probabilities: [Double], classes: [IdentifierClass]) -> [ScoredName] {
        let topRows = probabilities.indices
            .sorted { probabilities[$0] > probabilities[$1] }
            .prefix(rowsMerged)
        var merged: [String: ScoredName] = [:]
        var order: [String] = []
        for row in topRows {
            let entry = (class: classes[row], probability: probabilities[row])
            if let existing = merged[entry.class.folded] {
                merged[entry.class.folded] = ScoredName(
                    name: existing.name,
                    score: existing.score + entry.probability,
                    kingdom: existing.kingdom,
                    taxa: existing.taxa + entry.class.taxa.filter { !existing.taxa.contains($0) }
                )
            } else {
                order.append(entry.class.folded)
                merged[entry.class.folded] = ScoredName(name: entry.class.folded, score: entry.probability,
                                                      kingdom: entry.class.kingdom, taxa: entry.class.taxa)
            }
        }
        return Array(order.compactMap { merged[$0] }
            .stableSorted(descendingBy: \.score)
            .prefix(namesKept))
    }

    /// The names file: little-endian float16, one row per class, widened to Float32.
    static func nameRows(from data: Data, classCount: Int, embeddingSize: Int) -> [Float]? {
        let count = classCount * embeddingSize
        guard data.count == count * MemoryLayout<Float16>.size else { return nil }
        var halves = [Float16](repeating: 0, count: count)
        _ = halves.withUnsafeMutableBytes { data.copyBytes(to: $0) }
        return halves.map { Float(Float16(bitPattern: $0.bitPattern.littleEndian)) }
    }
}

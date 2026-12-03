import Foundation

/// The numbers the photo suggestion rules run on, kept in one place so they can be tuned once the
/// owner has tried the identifier on real plants.
nonisolated struct IdentifierThresholds: Sendable, Equatable {
    /// How far down each model's list a name may sit and still count as both models agreeing.
    var sharedRankLimit = 3
    /// The lowest geometric mean of the two models' scores a shared name may have.
    var sharedMinimumScore = 0.2
    /// How many of BioCLIP 2's names are listed when it answers alone.
    var fallbackRankLimit = 5
    /// How far down either model's list a do-not-eat species is still shown.
    var dangerRankLimit = 5
    /// The score BioCLIP 2's top guess needs to answer alone, by what the guess is.
    var mushroomFallbackScore = 0.95
    var plantFallbackScore = 0.8
    var seaweedFallbackScore = 0.8

    static let standard = IdentifierThresholds()
}

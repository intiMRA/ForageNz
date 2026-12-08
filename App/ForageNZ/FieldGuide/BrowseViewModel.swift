import Foundation
import Observation

/// The field guide's search: the filter the user set, and the on-device model's reading of a
/// query asked "in plain words". The catalogue itself stays in `SpeciesStore`; the view passes
/// it in when it asks what to show.
@MainActor
@Observable
final class BrowseViewModel {
    /// Reads a query with the on-device model, or returns `nil` when it could not.
    typealias Reader = @MainActor (_ query: String, _ currentMonth: ForageMonth) async -> SpeciesSearch?

    struct SearchAndResult {
        let search: SpeciesSearch
        let results: [ForageSpecies]
    }

    private struct Reading {
        let query: String
        let search: SpeciesSearch
    }

    private struct ReadingNote {
        let query: String
        let text: LocalizedStringResource
    }

    var filter = SpeciesFilter()

    /// The model's reading of the query it was asked about, while the query still says the
    /// same thing. Editing the query drops it.
    private var reading: Reading?
    /// The query being read. The spinner shows only while the field still says it, so editing
    /// the query mid-read puts the word matches straight back.
    private var readingQuery: String?
    /// Set when a sentence could not be read, so the user knows why nothing changed.
    private var readingNote: ReadingNote?
    /// The read in flight, kept so asking again cancels it.
    @ObservationIgnored private var readingTask: Task<Void, Never>?

    @ObservationIgnored private let read: Reader
    @ObservationIgnored private let canRead: @MainActor () -> Bool

    init(
        read: @escaping Reader = PlainWordsSearch.read,
        canRead: @escaping @MainActor () -> Bool = { PlainWordsSearch.isAvailable }
    ) {
        self.read = read
        self.canRead = canRead
    }

    /// Whether the query on screen is the one the model is reading right now.
    var isReading: Bool { readingQuery == filter.query }

    /// The model's reading of the query on screen, if it has one.
    var currentReading: SpeciesSearch? {
        guard let reading, reading.query == filter.query else { return nil }
        return reading.search
    }

    /// Why the query on screen could not be read, if it was tried.
    var note: LocalizedStringResource? {
        guard let readingNote, readingNote.query == filter.query else { return nil }
        return readingNote.text
    }

    /// Offered once the query reads as a sentence, or whenever word search found nothing, and
    /// the query has not been read yet. Only offered where the on-device model can run.
    func offersPlainWords(foundNothing: Bool) -> Bool {
        let hasQuery = !filter.query.trimmingCharacters(in: .whitespaces).isEmpty
        return canRead() && hasQuery
            && (PlainWordsSearch.isWorthReading(filter.query) || foundNothing)
            && currentReading == nil
    }

    /// Asks the on-device model to read the query. The rows that come back are the guide's
    /// own; see `PlainWordsSearch`.
    func readPlainWords(currentMonth: ForageMonth) {
        let query = filter.query
        readingNote = nil
        readingTask?.cancel()
        readingQuery = query
        readingTask = Task {
            let search = await read(query, currentMonth)
            guard !Task.isCancelled else { return }
            readingQuery = nil
            guard filter.query == query else { return }
            if let search, !search.isEmpty {
                reading = Reading(query: query, search: search)
            } else {
                readingNote = ReadingNote(query: query, text: "Couldn't read that as a search. Showing word matches.")
            }
        }
    }

    /// A read the query has moved on from is stopped, not just ignored: the on-device model is
    /// slow and its answer would be thrown away.
    func queryChanged() {
        guard let readingQuery, readingQuery != filter.query else { return }
        stopReading()
    }

    func stopReading() {
        readingTask?.cancel()
        readingQuery = nil
    }

    /// What the list shows: the model's reading of the query while it still applies, else the
    /// typed search. A reading whose words match nothing falls back to its filters alone —
    /// "plants in season that grow on grass" should not come back empty because no entry says
    /// "plants".
    ///
    /// Returns the results with the search, so the catalogue is filtered once per draw.
    func searchAndResults(
        in species: [ForageSpecies],
        index: SpeciesSearch.Index,
        currentMonth: ForageMonth
    ) -> SearchAndResult {
        let search = currentReading ?? filter.search(currentMonth: currentMonth)
        let results = filter.apply(to: species, using: search, index: index)
        if currentReading != nil, results.isEmpty, search.recognisesFacets, !search.terms.isEmpty {
            let filtersOnly = search.withoutTerms
            return SearchAndResult(search: filtersOnly, results: filter.apply(to: species, using: filtersOnly, index: index))
        }
        return SearchAndResult(search: search, results: results)
    }
}

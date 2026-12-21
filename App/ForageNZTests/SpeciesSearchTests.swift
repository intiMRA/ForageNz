import Foundation
import Testing

@testable import ForageNZ

private func makeSpecies(
    id: String,
    commonName: String,
    maoriName: String? = nil,
    group: ForageGroup = .greens,
    origin: ForageOrigin = .introduced,
    months: [ForageMonth] = [],
    summary: SourcedText = "A plant.",
    habitat: SourcedText = "Ground.",
    habitats: [Habitat] = [],
    identification: SourcedText = "Green.",
    recipes: [Recipe] = [],
    uses: [SpeciesUse] = []
) -> ForageSpecies {
    ForageSpecies(
        id: id,
        commonName: commonName,
        maoriName: maoriName,
        scientificName: "Testus \(id)",
        group: group,
        origin: origin,
        caution: .straightforward,
        months: months,
        summary: summary,
        habitat: habitat,
        habitats: habitats,
        identification: identification,
        edibleParts: "Leaves.",
        preparation: "Boil.",
        recipes: recipes,
        uses: uses
    )
}

private func makeUse(_ kind: UseKind, recipe: String? = nil) -> SpeciesUse {
    SpeciesUse(kind: kind, parts: "Leaves.", method: "Steep.", recipes: recipe.map { [Recipe(title: $0, method: "Melt.")] } ?? [])
}

/// Runs every query twice — folding the text on the fly and through a prebuilt index, as the
/// screens do — so each test also holds the index to the same results.
private func ids(_ query: String, in species: [ForageSpecies], month: ForageMonth = .june) -> [String] {
    let filter = SpeciesFilter(query: query)
    let folded = filter.apply(to: species, currentMonth: month).map(\.id)
    let indexed = filter.apply(to: species, currentMonth: month, index: SpeciesSearch.Index(species)).map(\.id)
    #expect(indexed == folded, "a prebuilt index must match and rank exactly as folding on the fly")
    return indexed
}

@Suite("SpeciesSearch")
struct SpeciesSearchTests {
    @Test("Macrons, case and hyphens do not matter")
    func folding() {
        let species = [
            makeSpecies(id: "kanuka", commonName: "Kānuka", maoriName: "Kānuka"),
            makeSpecies(id: "tutae", commonName: "Tūtae-kākā")
        ]
        #expect(ids("kanuka", in: species) == ["kanuka"])
        #expect(ids("TUTAE KAKA", in: species) == ["tutae"])
        #expect(ids("tūtae-kākā", in: species) == ["tutae"])
    }

    @Test("A name match outranks the summary, which outranks the identification and habitat prose")
    func ranking() {
        let species = [
            makeSpecies(id: "prose", commonName: "Alpha", identification: "Grows near sorrel."),
            makeSpecies(id: "summary", commonName: "Beta", summary: "Tastes like sorrel."),
            makeSpecies(id: "name", commonName: "Sheep's sorrel")
        ]
        #expect(ids("sorrel", in: species) == ["name", "summary", "prose"])
    }

    @Test("Every word must be found, and filler words are not required")
    func everyWord() {
        let species = [
            makeSpecies(id: "both", commonName: "Watercress", identification: "White flowers."),
            makeSpecies(id: "one", commonName: "Dock", identification: "Green flowers.")
        ]
        #expect(ids("white flowers", in: species) == ["both"])
        #expect(ids("the white flowers by a", in: species) == ["both"])
    }

    @Test("Words that name a group, origin, habitat or month narrow by that facet")
    func facetWords() {
        let species = [
            makeSpecies(id: "march-fungus", commonName: "Field mushroom", group: .fungi, months: [.march]),
            makeSpecies(id: "may-fungus", commonName: "Wood ear", group: .fungi, months: [.may]),
            makeSpecies(id: "fruit", commonName: "Blackberry", group: .fruit, origin: .pest, months: [.march], habitats: [.disturbed]),
            makeSpecies(id: "endemic", commonName: "Kawakawa", group: .herbs, origin: .endemic, habitats: [.forest]),
            makeSpecies(id: "native", commonName: "Karamū", group: .fruit, origin: .native, months: [.may], habitats: [.coastal, .forest])
        ]
        #expect(ids("fungi march", in: species) == ["march-fungus"])
        #expect(ids("fruit in mar", in: species) == ["fruit"])
        #expect(Set(ids("what can I pick in March", in: species)) == ["march-fungus", "fruit", "endemic"])
        #expect(ids("berries weeds", in: species) == ["fruit"])
        #expect(ids("waste ground", in: species) == ["fruit"])
        #expect(Set(ids("native", in: species)) == ["endemic", "native"])
        #expect(ids("endemic", in: species) == ["endemic"])
        #expect(ids("coast", in: species) == ["native"])
        // Year-round entries are in season every month, as on the In season tab.
        #expect(Set(ids("in season", in: species, month: .march)) == ["march-fungus", "fruit", "endemic"])
    }

    @Test("The owner's approved habitat synonyms narrow by habitat, in the plural too")
    func habitatSynonyms() {
        let species = [
            makeSpecies(id: "cress", commonName: "Watercress", habitats: [.wetland]),
            makeSpecies(id: "dock", commonName: "Dock", habitats: [.grassland, .disturbed]),
            makeSpecies(id: "flax", commonName: "Mountain flax", habitats: [.alpine])
        ]
        #expect(ids("watercress stream", in: species) == ["cress"])
        #expect(ids("streams", in: species) == ["cress"])
        #expect(ids("paddocks", in: species) == ["dock"])
        #expect(ids("grass", in: species) == ["dock"])
        #expect(ids("car park", in: species) == ["dock"])
        #expect(ids("lakes", in: species) == ["cress"])
        // A synonym inside a species name does not hide that species.
        #expect(ids("mountain flax", in: species) == ["flax"])
    }

    @Test("Plurals read as their facet word only where English makes them so")
    func pluralRule() {
        typealias Vocabulary = SpeciesSearch.Vocabulary
        #expect(Vocabulary.facet(for: "beaches") == .habitat(.coastal))
        #expect(Vocabulary.facet(for: "dunes") == .habitat(.coastal))
        #expect(Vocabulary.facet(for: "estuaries") == .habitat(.coastal))
        #expect(Vocabulary.facet(for: "grasses") == .habitat(.grassland))
        #expect(Vocabulary.facet(for: "paddocks") == .habitat(.grassland))
        #expect(Vocabulary.facet(for: "mushrooms") == .group(.fungi))
        // "es" comes off only after ch/sh/ss/x/z, and "s" never off "ss"/"us"/"is".
        #expect(Vocabulary.facet(for: "seaes") == nil)
        #expect(Vocabulary.facet(for: "grasss") == nil)
    }

    @Test("Group words and synonyms narrow by group, in the plural too")
    func groupSynonyms() {
        let species = [
            makeSpecies(id: "field", commonName: "Field mushroom", group: .fungi),
            makeSpecies(id: "dock", commonName: "Dock", group: .greens),
            makeSpecies(id: "blackberry", commonName: "Blackberry", group: .fruit),
            makeSpecies(id: "kelp", commonName: "Kelp", group: .seaweed),
            makeSpecies(id: "horopito", commonName: "Horopito", group: .herbs)
        ]
        #expect(ids("fruits", in: species) == ["blackberry"])
        for word in ["mushrooms", "fungus", "toadstools"] { #expect(ids(word, in: species) == ["field"], "\(word)") }
        #expect(ids("algae", in: species) == ["kelp"])
        #expect(ids("spices", in: species) == ["horopito"])
    }

    @Test("Words that name a non-food use find every entry with that use, whatever its group")
    func useWords() {
        let species = [
            makeSpecies(id: "weld", commonName: "Weld", group: .useful, uses: [makeUse(.dye)]),
            makeSpecies(id: "dandelion", commonName: "Dandelion", uses: [makeUse(.dye), makeUse(.cosmetics)]),
            makeSpecies(id: "flax", commonName: "Harakeke", group: .useful, uses: [makeUse(.fibre)]),
            makeSpecies(id: "horsetail", commonName: "Soapwort", group: .useful, uses: [makeUse(.craft)]),
            makeSpecies(id: "dock", commonName: "Dock", summary: "Once used to dye wool.")
        ]
        for word in ["dye", "dye plants", "natural dyes"] { #expect(ids(word, in: species) == ["weld", "dandelion"], "\(word)") }
        for word in ["cosmetics", "skin care"] { #expect(ids(word, in: species) == ["dandelion"], "\(word)") }
        for word in ["weaving", "rope", "fiber"] { #expect(ids(word, in: species) == ["flax"], "\(word)") }
        #expect(ids("crafts", in: species) == ["horsetail"])
    }

    @Test("Seasons narrow by the New Zealand months, and \"now\" by this month")
    func seasons() {
        let species = [
            makeSpecies(id: "january", commonName: "Alpha", months: [.january]),
            makeSpecies(id: "april", commonName: "Beta", months: [.april]),
            makeSpecies(id: "july", commonName: "Gamma", months: [.july]),
            makeSpecies(id: "october", commonName: "Delta", months: [.october]),
            makeSpecies(id: "squash", commonName: "Winter squash", months: [.march])
        ]
        #expect(ids("summer", in: species) == ["january"])
        #expect(ids("autumn", in: species) == ["april", "squash"])
        #expect(ids("spring", in: species) == ["october"])
        // A season inside a species name does not hide that species.
        #expect(ids("winter", in: species) == ["squash", "july"])
        #expect(ids("winter squash", in: species) == ["squash"])
        for query in ["what is ripe now", "this month", "plants I can find now"] {
            let search = SpeciesSearch(query, currentMonth: .july)
            #expect(search.months == [.july], "\(query)")
            #expect(search.terms.isEmpty, "\(query)")
        }
    }

    @Test("\"Non-native\" is not read as native")
    func nonNative() {
        let species = [
            makeSpecies(id: "native", commonName: "Karamū", origin: .native),
            makeSpecies(id: "introduced", commonName: "Dock", origin: .introduced),
            makeSpecies(id: "pest", commonName: "Gorse", origin: .pest)
        ]
        #expect(ids("non-native", in: species) == ["introduced", "pest"])
        #expect(ids("exotic plants", in: species) == ["introduced", "pest"])
        #expect(ids("invasive", in: species) == ["pest"])
        #expect(ids("indigenous", in: species) == ["native"])
    }

    @Test("A dish is found by recipe title; anything else a title names is not")
    func dishes() {
        let recipe = Recipe(title: "Nettle soup with garlic", method: "Boil.")
        let species = [
            makeSpecies(id: "nettle", commonName: "Nettle", recipes: [recipe]),
            makeSpecies(id: "garlic", commonName: "Wild garlic"),
            makeSpecies(id: "yarrow", commonName: "Yarrow", uses: [makeUse(.cosmetics, recipe: "Yarrow balm")])
        ]
        #expect(ids("soup", in: species) == ["nettle"])
        #expect(ids("soups", in: species) == ["nettle"])
        let pie = makeSpecies(id: "apple", commonName: "Apple", recipes: [Recipe(title: "Apple pie", method: "Bake.")])
        #expect(ids("pies", in: [pie]) == ["apple"])
        #expect(ids("balm", in: species) == ["yarrow"])
        #expect(ids("garlic", in: species) == ["garlic"])
    }

    @Test("An entry named by the whole query is found even when one of its words names a facet")
    func nameBeatsFacet() {
        let species = [
            makeSpecies(id: "lawyer", commonName: "Bush lawyer", group: .fruit),
            makeSpecies(id: "forest", commonName: "Supplejack", habitats: [.forest])
        ]
        #expect(ids("bush lawyer", in: species) == ["lawyer"])
        #expect(ids("bush", in: species) == ["lawyer", "forest"])
    }

    @Test("A word inside a name is found, ranked below one that starts a word; prose is never matched mid-word")
    func wordStarts() {
        let species = [
            makeSpecies(id: "watercress", commonName: "Watercress"),
            makeSpecies(id: "cress", commonName: "Land cress"),
            makeSpecies(id: "prose", commonName: "Dock", identification: "Wash before eating.")
        ]
        #expect(ids("cress", in: species) == ["cress", "watercress"])
        #expect(ids("ash", in: species).isEmpty)
        // Only at the end of a name's word: "pean" ends European, "urop" is just inside it.
        let european = [makeSpecies(id: "plum", commonName: "European plum")]
        #expect(ids("pean", in: european) == ["plum"])
        #expect(ids("urop", in: european).isEmpty)
    }

    @Test("A plural word finds entries that say it in the singular")
    func pluralTerms() {
        let species = [
            makeSpecies(id: "root", commonName: "Alpha", identification: "A thick root."),
            makeSpecies(id: "cherry", commonName: "Sour cherry"),
            makeSpecies(id: "taro", commonName: "Taro", summary: "Eaten like a potato.")
        ]
        #expect(ids("potatoes", in: species) == ["taro"])
        #expect(ids("roots", in: species) == ["root"])
        #expect(ids("cherries", in: species) == ["cherry"])
    }

    @Test("The screen reports which words were read as facets")
    func recognised() {
        let search = SpeciesSearch("native fruit in season near the coast", currentMonth: .april)
        #expect(search.groups == [.fruit])
        #expect(search.origins == [.native, .endemic])
        #expect(search.habitats == [.coastal])
        #expect(search.months == [.april])
        #expect(search.terms.isEmpty)
        #expect(SpeciesSearch("kawakawa", currentMonth: .april).recognisesFacets == false)
    }

    @Test("Every facet word is one of the guide's own labels, or its singular or plural")
    func vocabularyComesFromLabels() {
        func words(_ labels: [String]) -> Set<String> {
            Set(labels.flatMap { SpeciesSearch.fold($0).split(separator: " ").map(String.init) })
        }
        func carried(_ word: String, by labels: [String]) -> Bool {
            if labels.map(SpeciesSearch.fold).contains(where: { $0.contains(word) }) { return true }
            let known = words(labels)
            return known.contains(word + "s")
                || (word.hasSuffix("s") && known.contains(String(word.dropLast())))
                || (word.hasSuffix("y") && known.contains(word.dropLast() + "ies"))
                || (word.hasSuffix("f") && known.contains(word.dropLast() + "ves"))
        }

        for (word, facet) in SpeciesSearch.Vocabulary.labels {
            let labels: [String] = switch facet {
            case .group(let group): [String(localized: group.displayName), group.rawValue]
            case .origins(let origins): origins.flatMap { [String(localized: $0.displayName), $0.rawValue] }
            case .habitat(let habitat):
                [String(localized: habitat.displayName), String(localized: habitat.shortLabel), habitat.rawValue]
            case .months(let months): months.flatMap { [$0.displayName, $0.shortName] }
            case .use(let use): [String(localized: use.displayName), use.rawValue]
            case .currentMonth: []
            }
            #expect(carried(word, by: labels), "\(word)")
        }
    }

    @Test("Every synonym is reachable as typed: folded, at most two words, and no label or filler already")
    func synonymsAreReachable() {
        for word in SpeciesSearch.Vocabulary.synonyms.keys {
            #expect(SpeciesSearch.fold(word) == word)
            #expect(word.split(separator: " ").count <= 2, "\(word)")
            #expect(SpeciesSearch.Vocabulary.labels[word] == nil, "\(word)")
            #expect(!SpeciesSearch.Vocabulary.filler.contains(word), "\(word)")
        }
    }
}

@Suite("PlainWordsSearch")
struct PlainWordsSearchTests {
    @Test("A reading keeps only words the user typed, so nothing the model makes up reaches the screen")
    func keepsTypedWordsOnly() {
        let reading = SearchReading(
            words: ["White", "flowers", "edible", "the"],
            groups: [.greens],
            origins: [.native],
            habitats: [.wetland],
            months: [.march]
        )
        let search = reading.search(keepingWordsFrom: "white flowers by the stream")
        #expect(search.terms == ["white", "flowers"])
        #expect(search.groups == [.greens])
        #expect(search.origins == [.native, .endemic])
        #expect(search.habitats == [.wetland])
        #expect(search.months == [.march])
    }

    @Test("A search built from parts matches like a typed one, and an empty one matches everything")
    func builtFromParts() {
        let species = [
            makeSpecies(id: "cress", commonName: "Watercress", habitats: [.wetland], identification: "White flowers."),
            makeSpecies(id: "dock", commonName: "Dock", habitats: [.wetland], identification: "Green flowers."),
            makeSpecies(id: "daisy", commonName: "Daisy", habitats: [.grassland], identification: "White flowers.")
        ]
        let search = SpeciesSearch(terms: ["White", "flowers"], habitats: [.wetland])
        #expect(SpeciesFilter().apply(to: species, using: search).map(\.id) == ["cress"])
        #expect(SpeciesFilter().apply(to: species, using: SpeciesSearch(terms: [])).count == 3)
    }

    @Test("Dropping a reading's words keeps its filters")
    func withoutTerms() {
        let search = SpeciesSearch(terms: ["plants"], habitats: [.grassland], months: [.november])
        let filtersOnly = search.withoutTerms
        #expect(filtersOnly.terms.isEmpty)
        #expect(filtersOnly.habitats == [.grassland])
        #expect(filtersOnly.months == [.november])
    }

    @Test("Only a query longer than four characters is worth the model's time")
    func worthReading() {
        #expect(PlainWordsSearch.isWorthReading("white flowers by a stream"))
        #expect(PlainWordsSearch.isWorthReading("kawakawa"))
        #expect(!PlainWordsSearch.isWorthReading("kawa"))
        #expect(!PlainWordsSearch.isWorthReading(""))
    }
}

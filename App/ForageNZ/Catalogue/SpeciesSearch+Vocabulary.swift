import Foundation

extension SpeciesSearch {
    /// What a word in a query narrows the guide by.
    enum Facet: Hashable {
        case group(ForageGroup)
        case origins(Set<ForageOrigin>)
        case habitat(Habitat)
        case months(Set<ForageMonth>)
        case use(UseKind)
        /// Whatever month it is: "in season", "now".
        case currentMonth
    }

    /// The words that name a facet, folded, and the words that mean nothing to a search.
    enum Vocabulary {
        /// The facet a word or two-word phrase names — a label or a synonym, as typed or in the
        /// plural ("streams", "mushrooms").
        static func facet(for words: String) -> Facet? {
            [words, singular(words)].lazy.compactMap { labels[$0] ?? synonyms[$0] }.first
        }

        /// The guide's own words: each comes from a label the app shows (`displayName`,
        /// `shortLabel` or the raw value). `SpeciesSearchTests` fails any the labels do not carry.
        ///
        /// "native" takes in the endemic entries too: endemic species are native ones found
        /// nowhere else.
        static let labels: [String: Facet] = facets([
            .group(.greens): ["greens", "leaves", "leaf"],
            .group(.herbs): ["herb", "flavour"],
            .group(.fruit): ["fruit", "berry"],
            .group(.fungi): ["fungi"],
            .group(.seaweed): ["seaweed"],
            .group(.nuts): ["nut", "seed"],
            .group(.useful): ["useful"],
            .origins([.endemic]): ["endemic"],
            .origins([.native, .endemic]): ["native"],
            .origins([.introduced]): ["introduced"],
            .origins([.pest]): ["weed", "pest"],
            .habitat(.coastal): ["coastal", "coast", "shore"],
            .habitat(.forest): ["forest", "bush"],
            .habitat(.shrubland): ["shrubland", "hedgerow"],
            .habitat(.grassland): ["grassland", "pasture"],
            .habitat(.wetland): ["wetland", "riverbank"],
            .habitat(.alpine): ["alpine", "tussock"],
            .habitat(.urban): ["urban", "garden"],
            .habitat(.disturbed): ["disturbed", "waste ground", "disturbed ground"],
            .use(.dye): ["dye"],
            .use(.fibre): ["fibre", "weaving"],
            .use(.craft): ["craft", "household"],
            .use(.cosmetics): ["cosmetic"]
        ].merging(ForageMonth.allCases.map { (.months([$0]), [fold($0.displayName), fold($0.shortName)]) }) { first, _ in first })

        /// Words that mean a facet without being its label. The habitat words are mostly the ones
        /// `Tools/classify_habitats.py` reads as that habitat when it classifies the catalogue's
        /// prose. "mānuka" and "kānuka" are left out: as search words they are names. A name such
        /// as "sea rocket" or "winter squash" is still found whole (see `SpeciesSearchTests.nameBeatsFacet`).
        ///
        /// Listed for the owner in docs/plans/ai-search.md, tables A and D; change both together.
        static let synonyms: [String: Facet] = facets([
            .group(.fungi): ["mushroom", "fungus", "toadstool"],
            .group(.seaweed): ["algae"],
            .group(.herbs): ["spice", "seasoning"],
            .origins([.native, .endemic]): ["indigenous"],
            .origins([.introduced, .pest]): ["non native", "nonnative", "exotic", "naturalised", "naturalized"],
            .origins([.pest]): ["invasive", "noxious"],
            .use(.dye): ["dyeing", "natural dye"],
            .use(.fibre): ["fiber", "cordage", "rope", "basket", "basketry"],
            .use(.cosmetics): ["skincare", "skin care"],
            .currentMonth: ["in season", "now", "right now", "ripe now", "this month"],
            .months([.december, .january, .february]): ["summer"],
            .months([.march, .april, .may]): ["autumn"],
            .months([.june, .july, .august]): ["winter"],
            .months([.september, .october, .november]): ["spring"],
            .habitat(.coastal): [
                "coastline", "seashore", "foreshore", "beach", "dune", "sand dune", "estuary", "saltmarsh", "salt marsh",
                "tidal", "intertidal", "mangrove", "harbour", "rock pool", "reef", "seaside", "sea", "ocean"
            ],
            .habitat(.forest): ["woodland", "woods", "canopy", "understorey", "plantation", "podocarp", "shelter belt"],
            .habitat(.shrubland): ["scrub", "scrubland", "gorse", "broom", "hedge", "thicket", "bracken", "regenerating"],
            .habitat(.grassland): [
                "pastureland", "paddock", "meadow", "lawn", "grass", "grassy", "farmland", "farm", "turf",
                "playing field", "sports field"
            ],
            .habitat(.wetland): [
                "swamp", "swampy", "bog", "boggy", "marsh", "marshy", "river", "riverbed", "riverside", "stream",
                "streamside", "creek", "pond", "lake", "lakeside", "ditch", "drain", "seepage", "freshwater",
                "riparian", "waterlogged", "wet ground"
            ],
            .habitat(.alpine): ["subalpine", "scree", "herbfield", "treeline", "mountain", "high country", "snowline"],
            .habitat(.urban): [
                "suburb", "suburban", "city", "town", "berm", "street", "backyard", "allotment", "cemetery",
                "churchyard", "park"
            ],
            .habitat(.disturbed): [
                "roadside", "verge", "wayside", "wasteland", "railway", "rubbish", "vacant", "abandoned", "derelict",
                "fallow", "trackside", "footpath", "car park", "pavement", "kerb"
            ]
        ])

        /// Words that carry no meaning for a search, so "fruit in March" asks for fruit and
        /// March, not for entries whose text contains "in", and "what plants can I pick in March"
        /// is not left asking for entries that say "plants" and "pick".
        static let filler: Set<String> = [
            "a", "an", "the", "and", "or", "in", "on", "at", "by", "of", "with", "for", "to",
            "from", "near", "under", "around", "during", "what", "which", "where", "that", "this", "these",
            "there", "is", "are", "it", "do", "does", "have", "has", "can", "i", "my", "me", "some", "any",
            "pick", "find", "forage", "foraging", "grow", "growing", "grows", "look", "something", "things",
            "plant", "plants", "species"
        ]

        /// What people make, looked for in recipe titles. Only these: a title also names what else
        /// goes in, so "garlic" there would find every plant fried with garlic.
        static let dishes: Set<String> = [
            "balm", "beer", "biscuit", "bread", "cake", "casserole", "chip", "chocolate", "chutney", "cider",
            "coffee", "cordial", "cracker", "crumble", "curry", "dressing", "flour", "fritter", "gnocchi",
            "gratin", "hummus", "infusion", "jam", "jelly", "ketchup", "kimchi", "leather",
            "lemonade", "liqueur", "lotion", "muffin", "omelette", "pancake", "pasta", "pesto", "pickle", "pie",
            "porridge", "pudding", "quiche", "relish", "risotto", "salad", "salsa", "salve", "sauce", "shortbread",
            "smoothie", "soap", "sorbet", "soup", "stew", "syrup", "tart", "tea", "toner", "vinegar", "wine"
        ]

        /// `words` without a plural "ies", "es" or "s", or unchanged if it is not a plural.
        ///
        /// "ies" becomes "y" ("berries", "lilies"); "es" comes off only after the endings English
        /// adds it to ("beaches", "marshes", "grasses", "boxes", "potatoes"); "s" never comes off a word
        /// ending in "ss", "us" or "is", which are not plurals ("moss", "humus", "this").
        static func singular(_ words: String) -> String {
            let endsInIE = words.split(separator: .space).last.map { pluralsOfIE.contains(String($0)) } ?? false
            if words.hasSuffix("ies"), !endsInIE { return words.dropLast(3) + "y" }
            if ["ches", "shes", "sses", "xes", "zes", "atoes"].contains(where: words.hasSuffix) { return String(words.dropLast(2)) }
            if words.hasSuffix("s"), !["ss", "us", "is"].contains(where: words.hasSuffix) { return String(words.dropLast()) }
            return words
        }

        /// Plurals in "ies" that only lose their "s".
        private static let pluralsOfIE: Set<String> = ["pies", "smoothies", "cookies", "brownies"]

        /// Each word with its facet, from the words listed by facet. A word may repeat under one
        /// facet ("may" is both the name and the short name of May), never under two.
        private static func facets(_ words: [Facet: [String]]) -> [String: Facet] {
            Dictionary(words.flatMap { facet, words in words.map { ($0, facet) } }, uniquingKeysWith: { first, _ in first })
        }
    }
}

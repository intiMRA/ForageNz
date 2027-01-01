import Foundation
import Testing

@testable import ForageNZ

@Suite("Links in text")
@MainActor
struct TextLinkTests {
    /// The runs of `text` that carry a link, as (linked text, destination).
    private static func links(in text: AttributedString) -> [(String, URL)] {
        text.runs.compactMap { run in
            run.link.map { (String(text[run.range].characters), $0) }
        }
    }

    @Test("A source line's web address becomes a link, and the words around it do not")
    func linksTheAddressOnly() throws {
        let source = "Flora of New Zealand Online. CC BY 3.0 NZ. https://www.nzflora.info/factsheet/Taxon/Coprosma-robusta.html"
        let links = Self.links(in: AttributedString(linkingWebAddressesIn: source))

        #expect(links.count == 1)
        let (linked, url) = try #require(links.first)
        #expect(linked == "https://www.nzflora.info/factsheet/Taxon/Coprosma-robusta.html")
        #expect(url.absoluteString == linked)
    }

    @Test("Punctuation after an address is not part of the link")
    func trailingPunctuationIsLeftOut() throws {
        let source = "Yates, https://www.yates.co.nz/problem-solver/weeds/oxalis/, retrieved 15/10/2026."
        let (linked, _) = try #require(Self.links(in: AttributedString(linkingWebAddressesIn: source)).first)

        #expect(linked == "https://www.yates.co.nz/problem-solver/weeds/oxalis/")
    }

    @Test("A colon after an address ends the sentence, not the address")
    func trailingColonIsLeftOut() throws {
        let source = "Useful Temperate Plants, https://temperate.theferns.info/plant/Cucurbita+pepo: fruit and seeds"
        let (linked, url) = try #require(Self.links(in: AttributedString(linkingWebAddressesIn: source)).first)

        #expect(linked == "https://temperate.theferns.info/plant/Cucurbita+pepo")
        #expect(url.absoluteString == linked)
    }

    @Test("A placeholder in an address is not linked, and the address is not encoded twice")
    func placeholderIsLeftOut() throws {
        let specimen = "Allan Herbarium, https://scd.landcareresearch.co.nz/Specimen/CHR%20<number>"
        let (linkedSpecimen, specimenURL) = try #require(Self.links(in: AttributedString(linkingWebAddressesIn: specimen)).first)
        #expect(linkedSpecimen == "https://scd.landcareresearch.co.nz/Specimen/CHR%20")
        #expect(specimenURL.absoluteString == "https://scd.landcareresearch.co.nz/Specimen/CHR%20")

        let species = "NZPCN, https://www.nzpcn.org.nz/flora/species/<name>/"
        let (linkedSpecies, _) = try #require(Self.links(in: AttributedString(linkingWebAddressesIn: species)).first)
        #expect(linkedSpecies == "https://www.nzpcn.org.nz/flora/species/")
    }

    @Test("A long percent-encoded address is linked whole")
    func longEncodedAddressIsWhole() throws {
        let address = "https://kyoto-nonohana.jp/school/%E6%9D%89%E3%81%A7%E6%9F%93%E3%82%81%E3%82%8B%EF%BD%9E%E3%82%A4%E3%83%B3%E3%82%B9%E3%83%88%E3%83%A9%E3%82%AF%E3%82%BF%E3%83%BC%E9%A4%8A%E6%88%90%E8%AC%9B%E5%BA%A7/"
        let source = "Kyoto Nonohana, \(address), retrieved 03/12/2026"
        let (linked, url) = try #require(Self.links(in: AttributedString(linkingWebAddressesIn: source)).first)

        #expect(linked == address)
        #expect(url.absoluteString == address)
    }

    @Test("A bare domain is linked as http, with its closing bracket left out")
    func bareDomainInBrackets() throws {
        let source = "Plants For A Future (pfaf.org), retrieved 01/12/2026"
        let (linked, url) = try #require(Self.links(in: AttributedString(linkingWebAddressesIn: source)).first)

        #expect(linked == "pfaf.org")
        #expect(url.absoluteString == "http://pfaf.org")
    }

    @Test("A bare domain followed by a possessive links the domain only")
    func bareDomainPossessive() throws {
        let source = "Garden.org, garden.org's plant database"
        let links = Self.links(in: AttributedString(linkingWebAddressesIn: source))

        #expect(links.map(\.0) == ["Garden.org", "garden.org"])
    }

    @Test("Every address in a line is linked")
    func linksEveryAddress() {
        let source = "Te Aka, https://maoridictionary.co.nz/search?keywords=karamu; NZPCN, https://www.nzpcn.org.nz/flora/species/coprosma-robusta/"

        #expect(Self.links(in: AttributedString(linkingWebAddressesIn: source)).count == 2)
    }

    @Test("A line with no web address, or only an email address, keeps no link and its text")
    func plainLinesStayPlain() {
        for source in ["Langlands, Peter. Foraging New Zealand (2024), 'Karamū' entry.", "Contact author@example.com"] {
            let text = AttributedString(linkingWebAddressesIn: source)
            #expect(Self.links(in: text).isEmpty)
            #expect(String(text.characters) == source)
        }
    }

    @Test("The Poisons Centre number in the safety advice calls the Poisons Centre")
    func poisonsCentreNumberIsTappable() throws {
        let links = Self.links(in: SafetyView.poisoningAdvice)

        #expect(links.count == 1)
        let (linked, url) = try #require(links.first)
        #expect(linked == PoisonsCentre.displayNumber)
        #expect(url == PoisonsCentre.callURL)
    }

    @Test("A species link shows its label, linked to the page it opens, and keeps the words around it")
    func linksSpecies() throws {
        let warning = "Young [foxglove](forage-species:foxglove) rosettes look similar; unlike *it*, check the [hemlock](forage-species:hemlock) card."
        let text = AttributedString(linkingSpeciesIn: warning)
        let links = Self.links(in: text)

        #expect(String(text.characters) == "Young foxglove rosettes look similar; unlike *it*, check the hemlock card.")
        #expect(links.map(\.0) == ["foxglove", "hemlock"])
        #expect(links.map { SpeciesLink.speciesID(from: $0.1) } == [.foxglove, .hemlock])
    }

    @Test("Text with no species link is unchanged and unlinked")
    func plainTextStaysPlain() {
        let text = AttributedString(linkingSpeciesIn: "Cook it. See [notes](https://example.org).")
        #expect(String(text.characters) == "Cook it. See [notes](https://example.org).")
        #expect(Self.links(in: text).isEmpty)
    }

    @Test("Only the app's own scheme opens a species page")
    func otherSchemesOpenNothing() throws {
        #expect(SpeciesLink.speciesID(from: try #require(URL(string: "https://example.org/hemlock"))) == nil)
        #expect(SpeciesLink.speciesID(from: try #require(URL(string: "forage-species:not-a-species"))) == nil)
    }
}

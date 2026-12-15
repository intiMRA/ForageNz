import Foundation
import Testing

@testable import ForageNZ

@Suite("Widget link")
struct WidgetLinkTests {
    @Test("The photo link survives the trip through its URL, and other URLs are not widget links")
    func linksRoundTrip() throws {
        #expect(WidgetLink(url: try #require(WidgetLink.photoSuggestions.url)) == .photoSuggestions)
        #expect(WidgetLink(url: try #require(URL(string: "forage://species/hemlock"))) == nil)
        #expect(WidgetLink(url: try #require(URL(string: "https://example.org/photo"))) == nil)
    }
}

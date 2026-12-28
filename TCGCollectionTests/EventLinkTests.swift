import Foundation
import Testing
@testable import TCGCollection2

struct EventLinkTests {
    @Test(arguments: [
        "https://playriftbound.com/en-US/events/100000000000000001",
        "https://playriftbound.com/de-DE/events/100000000000000001",
        "https://www.playriftbound.com/de-DE/events/100000000000000001",
        "http://playriftbound.com/en-US/events/100000000000000001",
        "HTTPS://PlayRiftbound.com/en-US/events/100000000000000001",
        "playriftbound.com/en-US/events/100000000000000001",
        "www.playriftbound.com/en-US/events/100000000000000001",
        "https://playriftbound.com/en-US/events/100000000000000001/",
        "https://playriftbound.com/en-US/events/100000000000000001#players",
        "https://playriftbound.com/en-US/events/100000000000000001?tab=my-events&back=https://example.org/",
        "playriftbound.com/en-US/events/100000000000000001?back=https://example.org/",
        "playriftbound.com/en-US/events/100000000000000001#https://example.org/",
        "  \n https://playriftbound.com/en-US/events/100000000000000001\t ",
    ])
    func aLinkGivesItsNumber(text: String) {
        #expect(EventLink.id(in: text) == "100000000000000001")
    }

    @Test(arguments: [
        "", " ", "100000000000000001", "Nexus Night",
        "https://playriftbound.com/en-US/events?tab=my-events",
        "https://playriftbound.com/en-US/events/",
        "https://playriftbound.com/en-US/events/my-events",
        "https://playriftbound.com/en-US/events/1177a",
        "https://playriftbound.com/en-US/events/-5",
        "https://playriftbound.com/en-US/events/%31%32",
        "https://playriftbound.com/en-US/events/١٢٣",
        "https://playriftbound.com/en-US/events/123456789012345678901",
        "https://playriftbound.com/en-US/events/123/players",
        "https://playriftbound.com/en-US/decks/123",
        "https://playriftbound.com.example.org/en-US/events/123",
        "https://example.org/en-US/events/123",
        "https://example.org/?to=https://playriftbound.com/en-US/events/123",
        "example.org?to=https://playriftbound.com/en-US/events/123",
        "https://playriftbound.com@example.org/en-US/events/123",
        "https://events.playriftbound.com/en-US/events/123",
        "https://playriftbound.com:8080/en-US/events/123",
        "ftp://playriftbound.com/en-US/events/123",
        "https://playriftbound.com/en-US/events/123 and more",
    ])
    func anythingElseGivesNone(text: String) {
        #expect(EventLink.id(in: text) == nil)
    }

    @Test func aNumberHasUpToTwentyDigits() {
        #expect(EventLink.id(in: "playriftbound.com/en-US/events/7") == "7")
        #expect(EventLink.id(in: "playriftbound.com/en-US/events/12345678901234567890") == "12345678901234567890")
    }

    /// Only a paste is read at once; typing brings one character, or a few by a correction.
    @Test func aPasteIsManyCharactersAtOnce() {
        let link = "https://playriftbound.com/en-US/events/100000000000000001"
        let other = "https://playriftbound.com/en-US/events/200000000000000002"
        #expect(EventLink.isPaste(link, over: "") && EventLink.isPaste(link, over: "h") && EventLink.isPaste(link + " ", over: "a "))
        #expect(EventLink.isPaste(other, over: link))
        #expect(!EventLink.isPaste(link, over: link) && !EventLink.isPaste(link, over: String(link.dropLast())))
        #expect(!EventLink.isPaste("", over: link) && !EventLink.isPaste(String(link.dropLast(20)), over: link))
        #expect(EventLink.isPaste(String(link.dropLast(3)) + "124", over: link))
        #expect(EventLink.isPaste("https://example.org/", over: ""))
        #expect(!EventLink.isPaste("playriftbound.com", over: "playriftbound"))
        #expect(!EventLink.isPaste("aaaa", over: "aaaaaaaaaaaa") && !EventLink.isPaste("aaaaaaaaaaaaa", over: "aaaaaaaaaaaa"))
    }

    @Test func theAddressIsTheEnglishOne() {
        #expect(EventLink.url("100000000000000001").absoluteString
            == "https://playriftbound.com/en-US/events/100000000000000001")
    }

    @Test func theSessionKeepsNothingAndGivesUpAfter15Seconds() {
        let configuration = EventLink.session.configuration
        #expect(configuration.timeoutIntervalForResource == 15)
        #expect(configuration.httpCookieStorage == nil)
        #expect(!configuration.httpShouldSetCookies)
        #expect(configuration.httpCookieAcceptPolicy == .never)
        #expect(configuration.urlCache == nil)
        #expect(configuration.urlCredentialStorage == nil)
    }

    @Test func theSessionRefusesRedirectsToOtherSites() {
        #expect(EventLink.session.delegate is EventLink.OwnSiteOnly)
    }

    /// The redirect goes through a URLSession, with a protocol that answers in its place: no network.
    @Test func aRedirectToAnotherSiteIsNotFollowed() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [RedirectingProtocol.self]
        let fetcher = URLSessionFetcher(session: URLSession(configuration: configuration,
                                                            delegate: EventLink.OwnSiteOnly(), delegateQueue: nil))
        #expect(try await fetcher.data(from: URL(string: "https://playriftbound.com/away")!).1 == 302)
        #expect(try await fetcher.data(from: URL(string: "https://playriftbound.com/unsafe")!).1 == 302)
        #expect(try await fetcher.data(from: URL(string: "https://playriftbound.com/own")!).1 == 200)
    }
}

/// `/away`, `/unsafe` and `/own` redirect; every other address is a page.
private final class RedirectingProtocol: URLProtocol {
    static let targets = ["/away": "https://example.org/page", "/unsafe": "http://playriftbound.com/page",
                          "/own": "https://www.playriftbound.com/page"]

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        guard let url = request.url, let client else { return }
        let target = Self.targets[url.path]
        let response = HTTPURLResponse(url: url, statusCode: target == nil ? 200 : 302, httpVersion: nil,
                                       headerFields: target.map { ["Location": $0] })!
        if let target {
            client.urlProtocol(self, wasRedirectedTo: URLRequest(url: URL(string: target)!), redirectResponse: response)
        }
        client.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client.urlProtocolDidFinishLoading(self)
    }
}

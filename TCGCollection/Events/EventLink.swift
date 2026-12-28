import Foundation

/// The link of an event on playriftbound.com: `…/<language>/events/<number>`. The number is the same in every language.
nonisolated enum EventLink {
    private static let hosts: Set<String> = ["playriftbound.com", "www.playriftbound.com"]

    /// The event's number, or nil when `text` is anything but one event's link. The scheme may be missing.
    static func id(in text: String) -> String? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        // A query may hold a whole address.
        let hasScheme = text.prefix { !"?#".contains($0) }.contains("://")
        guard let link = URLComponents(string: hasScheme ? text : "https://" + text),
              ["http", "https"].contains(link.scheme?.lowercased()), isOwnSite(link) else { return nil }
        // "" before the first slash, the language, "events", the number, and "" after a trailing slash.
        var parts = link.percentEncodedPath.split(separator: "/", omittingEmptySubsequences: false)
        if parts.last == "" { parts.removeLast() }
        guard parts.count == 4, parts[0] == "", parts[1] != "", parts[2] == "events",
              (1...20).contains(parts[3].count), parts[3].utf8.allSatisfy({ (0x30...0x39).contains($0) }) else { return nil }
        return String(parts[3])
    }

    /// The English page of the event.
    static func url(_ id: String) -> URL {
        URL(string: "https://playriftbound.com/en-US/events")!.appending(path: id)
    }

    /// For the one request of a pasted link: nothing kept on the device, no cookies, 15 s in all.
    static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 15
        return URLSession(configuration: configuration, delegate: OwnSiteOnly(), delegateQueue: nil)
    }()

    /// Refuses a redirect to another site: the answer is then the redirect itself, a status other than 200.
    final class OwnSiteOnly: NSObject, URLSessionTaskDelegate {
        // The async form of this method crashes the compiler (Swift 6.4).
        func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
            let link = request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: true) }
            let isAllowed = link.map { $0.scheme?.lowercased() == "https" && EventLink.isOwnSite($0) } == true
            completionHandler(isAllowed ? request : nil)
        }
    }

    private static func isOwnSite(_ link: URLComponents) -> Bool {
        link.port == nil && link.user == nil && link.host.map { hosts.contains($0.lowercased()) } == true
    }
}

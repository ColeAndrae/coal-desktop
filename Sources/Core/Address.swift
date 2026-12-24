import Foundation

public enum Address {
    public static func safe(_ string: String) -> URL? {
        guard let url = URL(string: string), let scheme = url.scheme?.lowercased(),
              ["http", "https"].contains(scheme), let host = url.host, !host.isEmpty,
              url.user == nil, url.password == nil else { return nil }
        return url
    }

    public static func resolve(_ string: String) -> URL? {
        let query = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return nil }
        if let url = safe(query) { return url }
        if query.contains("://") || query.hasPrefix("/") || query.hasPrefix("~/") { return nil }
        let host = query.prefix { $0 != "/" && $0 != ":" }
        let local = host == "localhost" || host == "127.0.0.1" || query.hasPrefix("[::1]")
        if !query.contains(where: \.isWhitespace) && (local || host.contains(".")) {
            return safe((local ? "http://" : "https://") + query)
        }
        if query.range(of: "^[a-zA-Z][a-zA-Z0-9+.-]*:", options: .regularExpression) != nil { return nil }
        var search = URLComponents(string: "https://duckduckgo.com/")!
        search.queryItems = [URLQueryItem(name: "q", value: query)]
        search.percentEncodedQuery = search.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return search.url
    }
}

public struct Library: Codable {
    public var tabs: [String] = []
    public var saved: [String] = []
    public var selected = 0
    public init() {}
    public mutating func toggle(_ address: String) {
        guard Address.safe(address) != nil else { return }
        if saved.contains(address) { saved.removeAll { $0 == address } }
        else { saved.insert(address, at: 0) }
    }
}

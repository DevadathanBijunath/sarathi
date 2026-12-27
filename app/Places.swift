import AppKit

/// Opening apps, websites and searches. Only things you name are ever opened: no AI chooses an address.
/// The Windows version of this is windows/src/Places.cs.
enum Places {
    static let sites = ["youtube": "youtube.com", "gmail": "mail.google.com", "google": "google.com", "github": "github.com", "chatgpt": "chatgpt.com", "claude": "claude.ai", "netflix": "netflix.com", "wikipedia": "wikipedia.org",
        "instagram": "instagram.com", "facebook": "facebook.com", "whatsapp": "web.whatsapp.com", "twitter": "x.com", "x": "x.com", "reddit": "reddit.com", "linkedin": "linkedin.com", "pinterest": "pinterest.com", "discord": "discord.com/app", "twitch": "twitch.tv",
        "google docs": "docs.google.com", "google sheets": "sheets.google.com", "google slides": "slides.google.com", "google drive": "drive.google.com", "drive": "drive.google.com", "google classroom": "classroom.google.com", "classroom": "classroom.google.com", "google calendar": "calendar.google.com",
        "maps": "maps.google.com", "google maps": "maps.google.com", "google translate": "translate.google.com", "translate": "translate.google.com", "google photos": "photos.google.com", "google news": "news.google.com", "spotify": "open.spotify.com", "canva": "canva.com", "figma": "figma.com",
        "amazon": "amazon.in", "flipkart": "flipkart.com", "ebay": "ebay.com", "stack overflow": "stackoverflow.com", "bbc": "bbc.com", "bbc news": "bbc.com/news", "duolingo": "duolingo.com", "khan academy": "khanacademy.org", "prime video": "primevideo.com", "hotstar": "hotstar.com"]
    static let label = ["youtube": "YouTube", "github": "GitHub", "ebay": "eBay", "maps": "Google Maps", "images": "Google Images", "news": "Google News", "stackoverflow": "Stack Overflow", "playstore": "the Play Store"]

    // MARK: searching

    /// Sites you can search by name: "search for shoes on flipkart".
    static let engines = "google maps|maps|google images|images|google news|youtube|google|wikipedia|amazon|github|spotify|reddit|netflix|flipkart|ebay|pinterest|stack ?overflow|play ?store"
    static func engine(_ s: String) -> String { let n = s.lowercased().replacingOccurrences(of: " ", with: ""); return ["googlemaps": "maps", "googleimages": "images", "googlenews": "news"][n] ?? n }
    static func searchURL(_ q: String, _ site: String) -> URL? {
        let base = ["youtube": "https://www.youtube.com/results?search_query=", "wikipedia": "https://en.wikipedia.org/w/index.php?search=", "amazon": "https://www.amazon.in/s?k=", "github": "https://github.com/search?q=", "maps": "https://www.google.com/maps/search/?api=1&query=",
            "directions": "https://www.google.com/maps/dir/?api=1&destination=", "images": "https://www.google.com/search?udm=2&q=", "news": "https://news.google.com/search?q=", "spotify": "https://open.spotify.com/search/", "reddit": "https://www.reddit.com/search/?q=", "netflix": "https://www.netflix.com/search?q=",
            "flipkart": "https://www.flipkart.com/search?q=", "ebay": "https://www.ebay.com/sch/i.html?_nkw=", "pinterest": "https://www.pinterest.com/search/pins/?q=", "stackoverflow": "https://stackoverflow.com/search?q=", "playstore": "https://play.google.com/store/search?q="][site] ?? "https://www.google.com/search?q="
        return q.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")).flatMap { URL(string: base + $0) }
    }

    // MARK: which browser

    /// "github in chrome" -> ("github", "Google Chrome").
    static func browser(_ t: String) -> (String, String)? {
        guard let m = t.wholeMatch(of: #/(?i)(.+?) (?:in|on|using|with) (?:the |my )?(google chrome|chrome|safari|firefox|microsoft edge|edge|brave|opera|arc)(?: browser)?/#) else { return nil }
        let b = m.2.lowercased(); return (String(m.1), b.hasSuffix("chrome") ? "Google Chrome" : b.hasSuffix("edge") ? "Microsoft Edge" : b == "brave" ? "Brave Browser" : b.capitalized)
    }
    /// A web address you typed, like bbc.com or https://example.org/page. File names such as notes.txt aren't.
    static func address(_ x: String) -> URL? {
        guard x.wholeMatch(of: #/(?i)(https?:\/\/)?[a-z0-9-]+(\.[a-z0-9-]+)*\.[a-z]{2,}(:\d+)?([\/?#]\S*)?/#) != nil, x.firstMatch(of: #/(?i)^[^\/]+\.(?:app|txt|pdf|docx?|png|jpe?g|sh|command|dmg|pkg)$/#) == nil || x.lowercased().hasPrefix("http") else { return nil }
        return URL(string: x.lowercased().hasPrefix("http") ? x : "https://" + x)
    }

    // MARK: installed apps

    private static let nick = ["chrome": "google chrome", "edge": "microsoft edge", "vs code": "visual studio code", "vscode": "visual studio code", "code": "visual studio code", "word": "microsoft word", "excel": "microsoft excel", "powerpoint": "microsoft powerpoint", "outlook": "microsoft outlook", "teams": "microsoft teams",
        "settings": "system settings", "preferences": "system settings", "brave": "brave browser", "files": "finder", "file explorer": "finder"]
    static func installed() -> [String: String] {
        var o: [String: String] = ["finder": "/System/Library/CoreServices/Finder.app"]
        for d in ["/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities", NSHomeDirectory() + "/Applications"] {
            for f in (try? FileManager.default.contentsOfDirectory(atPath: d)) ?? [] where f.hasSuffix(".app") { let n = String(f.dropLast(4)).lowercased(); if o[n] == nil { o[n] = d + "/" + f } }
        }
        return o
    }
    /// The app you mean: its exact name first, or with `loose`, one with that word in its name (the shortest wins).
    static func app(_ name: String, loose: Bool, _ all: [String: String]) -> String? {
        let n = name.lowercased(); if n.isEmpty || n.contains("/") { return nil }
        if let p = all[n] ?? nick[n].flatMap({ all[$0] }) { return p }
        guard loose, n.count > 2 else { return nil }
        let w = n.split(separator: " ")
        return all.filter { k, _ in let have = k.split { !$0.isLetter && !$0.isNumber }; return w.allSatisfy(have.contains) || n.count > 3 && k.hasPrefix(n) }.min { ($0.key.count, $0.key) < ($1.key.count, $1.key) }?.value
    }

    // MARK: a tab that's already open

    /// Whether a tab's name is that site's own: "YouTube" or "lofi - YouTube", but not "Why I left YouTube today".
    static func isTab(_ title: String, _ site: String) -> Bool {
        let t = title.replacing(#/ [-–] (?:Memory usage|Sleeping|Audio playing|Pinned).*$/#, with: "").lowercased(), s = site.lowercased()
        return t == s || ["google", "x", "drive", "maps"].contains(s) == false && t.range(of: "[-–—|·:] \(NSRegularExpression.escapedPattern(for: s))$", options: .regularExpression) != nil
    }
    /// Goes to the site's tab in any open browser. Uses Accessibility, so only with Pilot mode on and allowed.
    static func switchToTab(_ site: String) -> Bool {
        guard Pilot.on, Pilot.allowed else { return false }
        let ids = ["com.apple.Safari", "com.google.Chrome", "com.microsoft.edgemac", "com.brave.Browser", "org.mozilla.firefox", "com.operasoftware.Opera", "company.thebrowser.Browser"], end = Date().addingTimeInterval(1.5)
        for a in NSWorkspace.shared.runningApplications where ids.contains(a.bundleIdentifier ?? "") { if Hands(a.processIdentifier).tab(before: end, { isTab($0, site) }) { a.activate(); return true } }
        return false
    }
}

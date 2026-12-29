import AppKit

/// Everyday control of the computer: settings pages, tabs, copy and paste, typing, windows, screenshots and screen recording.
/// The rules are the same on Windows (windows/src/Desk.cs). They're tried first, so none of this needs an AI.
enum Control {
    /// What you say | skill | details. "page:" and "app:" only count when I know that page or app.
    private static let table: [(String, String, String)] = [
        (#"(?:(?:turn|switch) (?:on|off) |enable |disable |put (?:it |this |my mac )?on )?(?:the |my )?(?:do not disturb|dnd)(?: mode)?(?: on| off)?"#, "settings", "do not disturb"),
        (#"(?:open |go (?:in)?to |launch |show |start |take me to )(?:up )?(?:me )?(?:the |my )?(?:system |mac |pc |computer |windows )?(?:settings?|preferences|control panel)(?: app)?"#, "open", "settings"),
        (#"(?:open |go (?:in)?to |go in |get into |take me (?:in)?to |launch |show |start )?(?:up )?(?:the |my )?(?:system |mac |pc |computer |windows )?(?:settings?|preferences|control panel)(?: app)?(?:(?:,? and then|,? then|,? and|,|\.)| to| for| on)? (?:(?:open|go (?:in)?to|go in|get (?:in)?to|take me (?:in)?to|bring up|look for|search for|click(?: on)?|select|choose|show|press|tap(?: on)?|find|into)(?: up)? )?(?:the |my )?(.+?)(?: (?:settings?|page|section|tab|option|menu))?"#, "settings", "page:$1"),
        (#"(?:(?:open|go (?:in)?to|go in|get (?:in)?to|take me (?:in)?to|bring up|look for|search for|click(?: on)?|select|choose|show|press|tap(?: on)?|find|into)(?: up)? )?(?:me )?(?:the |my )?(.+?) (?:settings?|preferences)(?: page| section)?"#, "settings", "page:$1"),
        (#"(?:(?:open|go (?:in)?to|go in|get (?:in)?to|take me (?:in)?to|bring up|look for|search for|click(?: on)?|select|choose|show|press|tap(?: on)?|find|into)(?: up)? )?(?:the |my )?(.+?) (?:in|on|from|under|inside) (?:the |my )?(?:system |mac |pc |computer |windows )?(?:settings?|preferences|control panel)(?: app)?"#, "settings", "page:$1"),
        (#"(?:turn|switch) (on|off) (?:the |my )?(wi-?fi|bluetooth|dark mode|light mode)"#, "switch", "$2 $1"),
        (#"(?:turn|switch) (?:the |my )?(wi-?fi|bluetooth|dark mode|light mode) (on|off)"#, "switch", "$1 $2"),
        (#"(?:enable|use|go|switch to|change to|activate) (?:the )?(dark mode|light mode)"#, "switch", "$1 on"),
        (#"(?:disable|disconnect|stop) (?:the |my )?(wi-?fi|bluetooth|dark mode)"#, "switch", "$1 off"),
        (#"(?:enable|activate) (?:the |my )?(wi-?fi|bluetooth)"#, "switch", "$1 on"),
        (#"(?:take |grab |get |make |do )?(?:me )?(?:an? )?(?:screen ?shot|snapshot|screen ?grab|capture|picture|photo|pic)(?: of)? (?:this |the |my )?(?:current |front |active |open )?(?:window|app)(?: only)?"#, "shot", "window"),
        (#"(?:take |grab |get |make |do )?(?:me )?(?:an? )?(?:screen ?shot|snapshot|screen ?grab|capture)(?: of)? (?:an? |the |this |some )?(?:selected |small |specific )?(?:area|part|region|section|selection|piece)(?: of (?:the |my )?screen)?"#, "shot", "area"),
        (#"(?:take |copy |get )?(?:me )?(?:an? |the |my )?(?:screen ?shot|screen)(?: and (?:copy|put|save) it)?(?: in)?(?: to|to)? (?:the |my )?clipboard|copy (?:a |the |my )?(?:screen ?shot|screen)"#, "shot", "copy"),
        (#"(?:take |grab |get |make |do |capture )?(?:me )?(?:an? |the |another )?(?:screen ?shot|snapshot|screen ?grab)(?: (?:of )?(?:this|it|that|now|right now|(?:my |the |this )?(?:whole |entire |full )?(?:screen|desktop|display|page|mac|computer|pc|laptop)))?|capture (?:the |my |this )?(?:whole |entire |full )?(?:screen|desktop|display)|(?:take |get )?(?:a )?(?:picture|photo|pic) of (?:my |the |this )?(?:screen|desktop|display)"#, "shot", ""),
        (#"(?:start |begin |take |make |do |capture )?(?:to )?(?:an? |the )?(?:record(?:ing)?|film|video)(?: an?)?(?: video)?(?: of)? (?:my |the |this |what's on my |what's on the )?(?:whole |entire |full )?(?:screen|display|desktop)(?: (?:recording|video))?(?: for (\d+|an?|one|two|three|five|ten|fifteen|twenty|thirty|sixty) ?(seconds?|secs?|s|minutes?|mins?|m))?"#, "record", "start $1 $2"),
        (#"(?:start |begin |take |make |do )?(?:an? |the |my )?screen ?-?(?:record(?:ing)?|capture video|video)(?: for (\d+|an?|one|two|three|five|ten|fifteen|twenty|thirty|sixty) ?(seconds?|secs?|s|minutes?|mins?|m))?"#, "record", "start $1 $2"),
        (#"(?:stop|end|finish|save)(?: the| my| this| screen)*(?: screen)? ?(?:recording|recorder)(?: (?:the |my )?screen)?|stop (?:filming|capturing)(?: (?:the |my )?screen)?|(?:stop|end) (?:the )?screen ?record"#, "record", "stop"),
        (#"(?:take |grab |get |make )?(?:me )?(?:an? )?(?:screen ?shot|snapshot|screen ?grab|picture|pic) of (?:the |my )?(?!me\b|phone|dell|laptop)(.+?)(?: app| window)?"#, "shot", "app:$1"),
        (#"(?:open |make |start )?(?:an? |another )?new (tab|window) (?:in|on) (?:the |my )?(google chrome|chrome|safari|firefox|microsoft edge|edge|brave|opera|arc)(?: browser)?"#, "keys", "new$1 in $2"),
        (#"close (?:all|every)(?: of)?(?: the| my)?(?: open)? tabs?"#, "keys", "closewindow"),
        (#"(?:open |put |show )?(?:the |my )?(.+?) (?:on|to) the left(?: side)?,? and (?:the |my )?(.+?) (?:on|to) the right(?: side)?"#, "window", "split $1 | $2"),
        (#"force (?:quit|close)(?: the| my)? (.+?)(?: app)?"#, "close", "$1"),
        (#"(?:what|which)(?: apps?| programs?| windows?)(?: do i have| are| is)(?: currently| still)? (?:open|running)(?: right now| now)?|(?:show|list|tell)(?: me)?(?: all)?(?: the| my)? (?:open|running) (?:apps?|programs?|windows)"#, "running", ""),
        (#"(?:open |launch |start |in |on |use |using )(?:up )?(?:the |my )?(google chrome|chrome|safari|firefox|microsoft edge|edge|brave|opera|arc)(?: browser)?(?:(?:,? and then|,? then|,? and|,|\.)) (?:open|go to|visit|load|go on)(?: up)? (?:the )?(.+)"#, "open", "$2 in $1"),
        (#"(?:open |launch |start |in |on )(?:up )?(?:the |my |a new )?(notes?|notepad|text ?edit|(?:microsoft )?word|pages|sticky notes)(?: app)?(?:(?:,? and then|,? then|,? and|,|\.))? (?:and )?(?:write|type|put|add|note)(?: down| in| the words?)? (.+)"#, "compose", "$1: $2"),
        (#"(?:write|type|put) (.+) (?:in|into|on) (?:the |my |a new )?(notes?|notepad|text ?edit|(?:microsoft )?word|pages|sticky notes)(?: app)?"#, "compose", "$2: $1"),
        (#"(?:open|make|create|start|begin)(?: me)? (?:a |another )?(?:new |blank )+note|new note"#, "compose", "notes: "),
        (#"type (?!in(?:to)? )(?:out |in )?(?:the words? )?(.+)"#, "typing", "$1"),
        (#"(?:make|create|add)(?: me)? (?:a |an )?(?:new )?folder(?: on| in)? (?:the |my )?(desktop|documents|downloads|pictures)(?: folder)? (?:called|named) (.+)"#, "newfolder", "$1/$2"),
        (#"(?:make|create|add|new)(?: me)? ?(?:a |an )?(?:new )?folder (?:called|named) (.+?)(?: (?:on|in|inside) (?:the |my )?(desktop|documents|downloads|pictures)(?: folder)?)?"#, "newfolder", "$2/$1"),
        (#"(?:empty|clear|clean)(?: out)? (?:the |my )?(?:trash|bin|recycle bin|trash can)|(?:open|show)(?: me)? (?:the |my )?(?:trash|bin|recycle bin)"#, "trash", ""),
        (#"(?:close|quit|exit|shut) (?:all|every)(?: of)?(?: the| my)?(?: open| running)? ?(?:apps?|windows|programs?|applications?|things)|(?:close|quit) everything"#, "closeall", ""),
        (#"(?:put|move|snap|send|tile)(?: this| the| my| it)*(?: window| app)? (?:to |on |onto )?(?:the )?(left|right)(?: hand)?(?: half| side)?(?: of (?:the |my )?screen)?"#, "window", "$1"),
        (#"maximi[sz]e(?: this| the| my| it)*(?: window| app)?|make (?:this |the |it )?(?:window )?(?:bigger|full size|fill the screen)"#, "window", "max"),
        (#"(?:split|divide)(?: the| my)? screen (?:with|between|for|into) (.+?) and (.+)|(?:put|open|show) (.+?) and (.+?) side by side"#, "window", "split $1$3 | $2$4"),
        (#"(?:switch|change|jump|flip)(?: over| back)? to (?:the |my )?(.+?)(?: app| window)?"#, "open", "app:$1"),
        (#"(?:open |start |turn on |launch )(?:up )?(?:the |my )?(?:camera|webcam)(?: app)?|take (?:an? )?(?:photo|picture|selfie|pic)(?: (?:of|with) (?:me|myself|us|my face))?"#, "open", "camera"),
        (#"(?:open |make |create |start )?(?:an? |another )?new tab"#, "keys", "newtab"),
        (#"(?:open |make )?(?:an? |another )?new window"#, "keys", "newwindow"),
        (#"close(?: this| the| that| current| my)* tab"#, "keys", "closetab"),
        (#"(?:re-?open|restore|bring back|undo close)(?: the| that| my| last| closed)* tab"#, "keys", "reopentab"),
        (#"(?:go to |show |switch to )?(?:the )?next tab|switch tabs?"#, "keys", "nexttab"),
        (#"(?:go to |show |switch to |go back to )?(?:the )?(?:previous|last) tab"#, "keys", "prevtab"),
        (#"close (?:this|the|that|current|the current)(?: window)?|close window"#, "keys", "closewindow"),
        (#"go back(?: (?:a|one) page)?|(?:previous|last) page|back"#, "keys", "back"),
        (#"go forwards?(?: (?:a|one) page)?|forwards?"#, "keys", "forward"),
        (#"(?:refresh|reload)(?: this| the| it)*(?: page| tab| site| website| browser)?"#, "keys", "reload"),
        (#"copy(?: (?:this|that|it|these|the selection|the text|this text|that text|everything selected))?"#, "keys", "copy"),
        (#"paste(?: (?:this|that|it|here|it here|that here))?"#, "keys", "paste"),
        (#"cut(?: (?:this|that|it|these|the selection|the text|this text|that text|everything selected))?"#, "keys", "cut"),
        (#"undo(?: (?:this|that|it|the last (?:thing|change)))?"#, "keys", "undo"),
        (#"redo(?: (?:this|that|it))?"#, "keys", "redo"),
        (#"(?:select|highlight) (?:all|everything)(?: (?:the )?text)?"#, "keys", "selectall"),
        (#"(?:save|download)(?: (?:this page|the page))|save(?: (?:this|that|it|my work|(?:the |this |my )?(?:file|document|page|doc)))?"#, "keys", "save"),
        (#"print(?: (?:this|it|(?:the |this )?(?:page|document|file)))"#, "keys", "print"),
        (#"(?:go |enter |exit |leave |make (?:it|this|(?:this |the )?window) |toggle )?full ?-?screen(?: mode)?"#, "keys", "fullscreen"),
        (#"hide (?:this|the|that|it)(?: window| app)?|minimi[sz]e(?: (?:this|it|the|my))*(?: window| app)?"#, "keys", "minimise"),
        (#"zoom in(?: a (?:bit|little))?|make (?:this |the )?(?:text|page) (?:bigger|larger)"#, "keys", "zoomin"),
        (#"zoom out(?: a (?:bit|little))?|make (?:this |the )?(?:text|page) smaller"#, "keys", "zoomout"),
        (#"(?:scroll|go|move|page) (?:to )?(?:the )?(?:very )?(?:all the way (?:down|to the bottom)|bottom)(?: of (?:the |this )?page)?"#, "keys", "bottom"),
        (#"(?:scroll|go|move|page) (?:to )?(?:the )?(?:very )?(?:all the way (?:up|to the top)|top)(?: of (?:the |this )?page)?|(?:scroll )?back to (?:the )?top"#, "keys", "top"),
        (#"(?:scroll|page) up(?: (?:a (?:bit|little)|more|again|the page))*"#, "keys", "up"),
        (#"(?:scroll|page)(?: down)?(?: (?:a (?:bit|little)|more|again|the page))*|keep scrolling"#, "keys", "down"),
        (#"(?:press|hit|tap|push) (?:the )?(enter|return|escape|esc|tab|space|space ?bar|delete|backspace|up|down|left|right)(?: arrow)?(?: key| button)?"#, "keys", "press $1"),
        (#"show(?: me)?(?: all)?(?: my| the)?(?: open)? windows|mission control|task view"#, "keys", "overview"),
    ]
    private static let rules: [(NSRegularExpression, String, String)] = table.map { (try! NSRegularExpression(pattern: "^(?:" + $0.0 + ")$", options: .caseInsensitive), $0.1, $0.2) }

    static func parse(_ raw: String) -> Act? {
        let t = Rules.tidy(raw).replacingOccurrences(of: "’", with: "'"), n = t as NSString; if n.length > 400 { return nil }
        if t.range(of: "(?i)^rename (?:this|that|the|my) (?:\\w+ )?(?:file|folder|document|photo|picture)\\b", options: .regularExpression) != nil { return .no(raw) }
        for (r, skill, detail) in rules {
            guard let m = r.firstMatch(in: t, range: NSRange(location: 0, length: n.length)) else { continue }
            var d = detail; for i in stride(from: 4, through: 1, by: -1) { d = d.replacingOccurrences(of: "$\(i)", with: i < m.numberOfRanges && m.range(at: i).location != NSNotFound ? n.substring(with: m.range(at: i)) : "") }
            d = d.trimmingCharacters(in: .whitespaces)
            if d.hasPrefix("page:") { d = String(d.dropFirst(5)); if page(d) == nil { continue } }
            if d.hasPrefix("app:") { d = String(d.dropFirst(4)); if !known(d) { continue }; if skill == "shot" { d = "window of " + d } }
            if skill == "open" { return .open(d) }
            if skill == "record", d.hasPrefix("start") { return .mac("record", "start", seconds(d)) }
            return .mac(skill, ["typing", "compose", "newfolder"].contains(skill) ? d : d.lowercased(), 0)
        }
        return nil
    }
    /// "start two minutes" -> 120. 0 means until you say stop.
    static func seconds(_ d: String) -> Int {
        let w = d.lowercased().split(separator: " ").map(String.init); guard w.count > 2, let n = Rules.number(Substring(w[1])) else { return 0 }
        return min(3600, n * (w[2].hasPrefix("m") ? 60 : 1))
    }
    private static func known(_ x: String) -> Bool { let l = x.lowercased(); return !l.contains(" mode") && (Places.sites[l] != nil || findApp(l, false) != nil || NSWorkspace.shared.runningApplications.contains { $0.activationPolicy == .regular && ($0.localizedName ?? "").lowercased().contains(l) }) }

    private static func findApp(_ x: String, _ loose: Bool) -> String? { Places.app(x, loose: loose, Places.installed()) }
    /// One job that has an "and" in it, like "open settings and then privacy", so it isn't cut in two.
    static func whole(_ s: String) -> Bool {
        switch parse(s) {
        case .open(let x)?: return x.contains(" in ")
        case .mac(let k, let x, _)?: return k == "settings" || k == "window" || k == "compose" && x.range(of: "(?i)(?:,| and| then) (?:then )?(?:open|take|close|play|turn|record|remind|lock) ", options: .regularExpression) == nil
        default: return false
        }
    }

    // MARK: settings

    private static let prefs = "com.apple.", privacy = "com.apple.settings.PrivacySecurity.extension"
    private static let pages: [(String, String)] = [
        ("camera", privacy + "?Privacy_Camera"), ("microphone|\\bmic\\b", privacy + "?Privacy_Microphone"), ("screen (?:and system audio )?record", privacy + "?Privacy_ScreenCapture"), ("location", privacy + "?Privacy_LocationServices"),
        ("full disk", privacy + "?Privacy_AllFiles"), ("files and folders", privacy + "?Privacy_FilesAndFolders"), ("automation", privacy + "?Privacy_Automation"), ("privacy.*accessibility|accessibility permission", privacy + "?Privacy_Accessibility"), ("privacy|security|permission|firewall|filevault", privacy),
        ("^(?:the )?storage", "com.apple.settings.Storage"), ("startup|log ?in items?", "com.apple.LoginItems-Settings.extension"), ("wi-?fi|internet|wireless", "com.apple.wifi-settings-extension"), ("bluetooth|headphones?|airpods", "com.apple.BluetoothSettings"),
        ("vpn|network|airplane|hotspot|ethernet", "com.apple.Network-Settings.extension"), ("wallpaper|background", "com.apple.Wallpaper-Settings.extension"), ("dark mode|light mode|appearance|theme|accent", "com.apple.Appearance-Settings.extension"),
        ("sound|volume|speakers?|audio", "com.apple.Sound-Settings.extension"), ("lock ?screen", "com.apple.Lock-Screen-Settings.extension"), ("screen ?saver", "com.apple.ScreenSaver-Settings.extension"), ("screen ?time", "com.apple.Screen-Time-Settings.extension"),
        ("display|screen|brightness|night shift|resolution|monitor", "com.apple.Displays-Settings.extension"), ("print|scan", "com.apple.Print-Scan-Settings.extension"), ("uninstall|remove .*app", "com.apple.settings.Storage"), ("updates?", "com.apple.Software-Update-Settings.extension"), ("mouse", "com.apple.Mouse-Settings.extension"),
        ("track ?pad", "com.apple.Trackpad-Settings.extension"), ("keyboard|dictation|shortcuts?", "com.apple.Keyboard-Settings.extension"), ("accessibility|voice ?over|text size|font", "com.apple.Accessibility-Settings.extension"), ("battery|power|energy", "com.apple.Battery-Settings.extension"),
        ("notifications?", "com.apple.Notifications-Settings.extension"), ("focus|do not disturb|\\bdnd\\b", "com.apple.Focus-Settings.extension"), ("users?|accounts?|groups", "com.apple.Users-Groups-Settings.extension"), ("password|touch id|fingerprint", "com.apple.Touch-ID-Settings.extension"),
        ("date|time zone|time|clock", "com.apple.Date-Time-Settings.extension"), ("language|region", "com.apple.Localization-Settings.extension"), ("sharing|airdrop|handoff", "com.apple.Sharing-Settings.extension"), ("siri|apple intelligence", "com.apple.Siri-Settings.extension"), ("spotlight|search", "com.apple.Spotlight-Settings.extension"),
        ("dock|desktop|stage manager|widgets?|hot corners", "com.apple.Desktop-Settings.extension"), ("control cent|menu bar", "com.apple.ControlCenter-Settings.extension"), ("apple (?:id|account)|icloud", "com.apple.systempreferences.AppleIDSettings"), ("^general$", "com.apple.General-Settings.extension"), ("^about|this mac", "com.apple.SystemProfiler.AboutExtension")]
    /// Short names only, so "settings and play some music" isn't taken for a page.
    static func anyPage(_ x: String) -> String? { pages.first { x.range(of: "(?i)" + $0.0, options: .regularExpression) != nil }?.1 }
    /// Something you do to the computer. A web search is never the answer to one of these.
    static func isCommand(_ x: String) -> Bool { x.range(of: "(?i)^(?:open|click|double.?click|right.?click|press|tap|turn|switch|toggle|enable|disable|scroll|move|drag|resize|rename|delete|copy|paste|cut|close|quit|hide|minimi[sz]e|maximi[sz]e|record|capture|screenshot|type|select|save|print|connect|disconnect|install|uninstall|empty|unmute|zoom|go back|refresh|reload)\\b", options: .regularExpression) != nil }
    static func page(_ x: String) -> String? { x.split(separator: " ").count > 5 || x.range(of: "(?i)^(?:play|write|type|remind|add|search|tell|close|turn|set)\\b|\\b(?:and|then) (?:then )?(?:take|open|play|turn|close|set|search|record|show|start|stop|tell|remind|type|write|add|lock|scroll)\\b", options: .regularExpression) != nil ? nil : pages.first { x.range(of: "(?i)" + $0.0, options: .regularExpression) != nil }?.1 }

    // MARK: doing

    /// Puts Sarathi's own window away first, so keys go to the app you were using.
    static var aside: () -> Void = {}, say: (String) -> Void = { _ in }
    private static func later(_ s: Double, _ f: @escaping () -> Void) { DispatchQueue.main.asyncAfter(deadline: .now() + s, execute: f) }
    private static var front: NSRunningApplication? { NSWorkspace.shared.frontmostApplication.flatMap { $0.processIdentifier == getpid() ? nil : $0 } }
    private static func press(_ k: CGKeyCode, _ f: CGEventFlags = []) { for down in [true, false] { let e = CGEvent(keyboardEventSource: nil, virtualKey: k, keyDown: down); e?.flags = f; e?.post(tap: .cghidEventTap); usleep(12000) } }
    private static func write(_ s: String) {   // each letter as itself, whatever the keyboard layout
        DispatchQueue.global().async { for c in s { if c == "\n" { press(36); continue }; let u = Array(String(c).utf16); for down in [true, false] { let e = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down); e?.flags = []; e?.keyboardSetUnicodeString(stringLength: u.count, unicodeString: u); e?.post(tap: .cghidEventTap) }; usleep(6000) } }
    }
    private static let combos: [String: (CGKeyCode, CGEventFlags, String)] = [
        "newtab": (17, .maskCommand, "New tab."), "newwindow": (45, .maskCommand, "New window."), "closetab": (13, .maskCommand, "Closed the tab."), "closewindow": (13, .maskCommand, "Closed it."), "reopentab": (17, [.maskCommand, .maskShift], "Brought it back."),
        "nexttab": (48, .maskControl, "Next tab."), "prevtab": (48, [.maskControl, .maskShift], "Previous tab."), "back": (33, .maskCommand, "Going back."), "forward": (30, .maskCommand, "Going forward."), "reload": (15, .maskCommand, "Refreshing."),
        "copy": (8, .maskCommand, "Copied."), "paste": (9, .maskCommand, "Pasted."), "cut": (7, .maskCommand, "Cut."), "undo": (6, .maskCommand, "Undone."), "redo": (6, [.maskCommand, .maskShift], "Redone."), "selectall": (0, .maskCommand, "Selected it all."), "save": (1, .maskCommand, "Saving."), "print": (35, .maskCommand, "Here's the print window. You press Print."),
        "fullscreen": (3, [.maskCommand, .maskControl], "Full screen."), "minimise": (46, .maskCommand, "Minimised."), "zoomin": (24, .maskCommand, "Bigger."), "zoomout": (27, .maskCommand, "Smaller."), "down": (121, [], "Scrolling down."), "up": (116, [], "Scrolling up."), "bottom": (119, [], "To the bottom."), "top": (115, [], "To the top."), "overview": (126, .maskControl, "Here are your windows."),
        "press enter": (36, [], "Pressed Return."), "press return": (36, [], "Pressed Return."), "press escape": (53, [], "Pressed Escape."), "press esc": (53, [], "Pressed Escape."), "press tab": (48, [], "Pressed Tab."), "press space": (49, [], "Pressed Space."), "press spacebar": (49, [], "Pressed Space."), "press space bar": (49, [], "Pressed Space."),
        "press delete": (51, [], "Pressed Delete."), "press backspace": (51, [], "Pressed Delete."), "press up": (126, [], "Up."), "press down": (125, [], "Down."), "press left": (123, [], "Left."), "press right": (124, [], "Right.")]
    private static func blocked() -> String? { if Pilot.allowed { return nil }; Pilot.askPermission(); return Pilot.needs }

    /// Nil when it isn't one of mine.
    static func perform(_ s: String, _ x: String, _ n: Int, open: (URL) -> Void) -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser
        switch s {
        case "keys":
            let part = x.components(separatedBy: " in ")
            guard let k = combos[part[0]] else { return nil }; if let b = blocked() { return b }
            if ["closetab", "closewindow", "save", "print", "paste", "cut"].contains(x), front == nil { return "Click the window you mean first, then ask me again." }
            if part.count == 2 {
                let name = Places.browser("x in " + part[1])?.1 ?? part[1]; guard let p = findApp(name, true) else { return "I can't find \(name) on this Mac." }
                aside(); NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: p), configuration: .init()); var tries = 0
                func go() { tries += 1; if front?.bundleURL?.path == p { later(0.4) { press(k.0, k.1) } } else if tries < 30 { later(0.25, go) } }; later(0.3, go); return k.2
            }
            aside(); later(0.2) { press(k.0, k.1) }; return k.2
        case "running":
            let l = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.processIdentifier != getpid() }.compactMap(\.localizedName).sorted(); return l.isEmpty ? "Nothing's open." : "Open now: " + l.joined(separator: ", ") + "."
        case "typing": if let b = blocked() { return b }; aside(); later(0.25) { write(x) }; return "Typed it."
        case "compose":
            let p = x.components(separatedBy: ": "), l = p[0].lowercased(), text = p.dropFirst().joined(separator: ": ").trimmingCharacters(in: .whitespaces), name = l.contains("word") ? "Microsoft Word" : l.hasPrefix("page") ? "Pages" : l.hasPrefix("stick") ? "Stickies" : l.hasPrefix("text") || l == "notepad" ? "TextEdit" : "Notes"
            guard let app = findApp(name, false) else { return "I can't find \(name) on this Mac." }; if let b = blocked() { return b }
            aside(); NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: app), configuration: .init())
            var tries = 0; func go() { tries += 1; if front?.localizedName == name || front?.bundleURL?.path == app { later(0.8) { press(45, .maskCommand); if !text.isEmpty { later(name == "Microsoft Word" || name == "Pages" ? 2 : 0.8) { if front?.bundleURL?.path == app { write(text) } } } } } else if tries < 40 { later(0.25, go) } else { say("\(name) took too long to open, so I didn't write anything.") } }
            later(0.5, go); return text.isEmpty ? "New note." : "Writing it in \(name)."
        case "settings":
            if let p = anyPage(x) { open(URL(string: "x-apple.systempreferences:" + p)!); let name = x.lowercased().contains("privacy") ? "Privacy & Security" : x; return "Here's \(name) in System Settings." }
            open(URL(string: "x-apple.systempreferences:")!); return "I opened System Settings, but I don't know a page for “\(x)”. Try its search box."
        case "switch":
            let on = x.hasSuffix(" on")
            if x.contains("dark") || x.contains("light") {
                let dark = x.contains("dark") == on, r = Store.sh("/usr/bin/osascript", ["-e", "tell application \"System Events\" to tell appearance preferences to set dark mode to \(dark)"])
                if r.code == 0 { return dark ? "Dark mode is on." : "Light mode is on." }; open(URL(string: "x-apple.systempreferences:" + page("appearance")!)!); return "macOS blocked that. Allow SARATHI to control System Events in Privacy & Security, Automation. Here's the page to change it yourself."
            }
            if x.contains("fi") {
                let list = Store.sh("/usr/sbin/networksetup", ["-listallhardwareports"]).out, dev = list.firstMatch(of: #/Wi-Fi\nDevice: (\w+)/#).map { String($0.1) } ?? "en0"
                _ = Store.sh("/usr/sbin/networksetup", ["-setairportpower", dev, on ? "on" : "off"]); let now = Store.sh("/usr/sbin/networksetup", ["-getairportpower", dev]).out
                if now.lowercased().contains(on ? ": on" : ": off") { return on ? "Wi-Fi is on." : "Wi-Fi is off. I can't look things up until it's back on." }
            }
            open(URL(string: "x-apple.systempreferences:" + (page(x) ?? ""))!); return "macOS doesn't let apps change that one. Here's the switch."
        case "brightness":
            typealias Get = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32; typealias Put = @convention(c) (UInt32, Float) -> Int32
            if let l = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW), let g = dlsym(l, "DisplayServicesGetBrightness"), let p = dlsym(l, "DisplayServicesSetBrightness") {
                var v: Float = 0; let id = CGMainDisplayID()
                if unsafeBitCast(g, to: Get.self)(id, &v) == 0 { v = x == "set" ? Float(n) / 100 : v + (x == "up" ? 0.15 : -0.15); v = min(1, max(0.05, v)); if unsafeBitCast(p, to: Put.self)(id, v) == 0 { return "Brightness is \(Int((v * 100).rounded()))%." } }
            }
            open(URL(string: "x-apple.systempreferences:" + page("display")!)!); return "This screen doesn't let apps change its brightness. Here's the slider."
        case "shot":
            if !CGPreflightScreenCaptureAccess() { CGRequestScreenCaptureAccess(); return noScreen }
            let f = home.appendingPathComponent("Desktop/Screenshot \(stamp()).png"); var a = ["-x"]
            if x.hasPrefix("window") {
                let l = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? [], who = x.hasPrefix("window of ") ? String(x.dropFirst(10)) : ""
                let pid = who.isEmpty ? front?.processIdentifier : NSWorkspace.shared.runningApplications.first { $0.activationPolicy == .regular && ($0.localizedName ?? "").lowercased().contains(who) }?.processIdentifier
                guard let w = l.first(where: { $0[kCGWindowOwnerPID as String] as? Int32 == pid && $0[kCGWindowLayer as String] as? Int == 0 }), let id = w[kCGWindowNumber as String] as? Int else { return "I can't see a window to take a picture of." }; a.append("-o"); a.append("-l\(id)")
            }
            if x == "area" { a.append("-i") }; if x == "copy" { a.append("-c") } else { a.append(f.path) }
            aside(); let p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); p.arguments = a
            p.terminationHandler = { _ in DispatchQueue.main.async { if x == "copy" { return }; if FileManager.default.fileExists(atPath: f.path) { NSWorkspace.shared.activateFileViewerSelecting([f]) } else if x != "area" { say("The screenshot didn't save. " + noScreen) } } }
            later(0.35) { do { try p.run() } catch { say("The screenshot didn't work.") } }; return x == "area" ? "Drag over the part you want." : x == "copy" ? "Copied. Paste it anywhere." : "Saved on your Desktop."
        case "record": return x == "stop" ? stopRecording() : startRecording(n)
        case "newfolder":
            let p = x.components(separatedBy: "/"), place = p[0].isEmpty ? "Desktop" : p[0].capitalized, name = p.dropFirst().joined(separator: "-").trimmingCharacters(in: CharacterSet(charactersIn: " .\"'“”")); if name.isEmpty { return "What should the folder be called?" }
            let u = home.appendingPathComponent(place).appendingPathComponent(String(name.prefix(80))); if FileManager.default.fileExists(atPath: u.path) { NSWorkspace.shared.activateFileViewerSelecting([u]); return "There's already a \(name) in \(place). Here it is." }
            do { try FileManager.default.createDirectory(at: u, withIntermediateDirectories: false); NSWorkspace.shared.activateFileViewerSelecting([u]); return "Made the folder \(name) in \(place)." } catch { return "macOS blocked that. Allow SARATHI in Privacy & Security, Files & Folders." }
        case "trash": _ = Store.sh("/usr/bin/osascript", ["-e", "tell application \"Finder\"", "-e", "activate", "-e", "open trash", "-e", "end tell"]); return "Here's the Trash. Emptying it can't be undone, so you press Empty."
        case "closeall":
            let l = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0.bundleIdentifier != "com.apple.finder" && $0.processIdentifier != getpid() }; l.forEach { $0.terminate() }
            return l.isEmpty ? "Nothing's open." : "Closing \(l.count) app\(l.count == 1 ? "" : "s"). Any with unsaved work will ask you first."
        case "window":
            if let b = blocked() { return b }; guard let screen = NSScreen.main else { return nil }; let v = screen.visibleFrame, top = (NSScreen.screens.first?.frame.maxY ?? v.maxY) - v.maxY
            func put(_ a: NSRunningApplication, _ part: String) -> Bool {
                let r = CGRect(x: part == "right" ? v.minX + v.width / 2 : v.minX, y: top, width: part == "max" ? v.width : v.width / 2, height: v.height), e = AXUIElementCreateApplication(a.processIdentifier); var w: CFTypeRef?
                if AXUIElementCopyAttributeValue(e, "AXFocusedWindow" as CFString, &w) != .success || w == nil { var l: CFTypeRef?; AXUIElementCopyAttributeValue(e, "AXWindows" as CFString, &l); w = (l as? [AXUIElement])?.first }
                guard let w else { return false }; let win = w as! AXUIElement; var o = r.origin, z = r.size
                for _ in 0..<2 { AXUIElementSetAttributeValue(win, "AXPosition" as CFString, AXValueCreate(.cgPoint, &o)!); AXUIElementSetAttributeValue(win, "AXSize" as CFString, AXValueCreate(.cgSize, &z)!) }
                AXUIElementPerformAction(win, "AXRaise" as CFString); return true
            }
            if x.hasPrefix("split ") {
                let names = x.dropFirst(6).components(separatedBy: " | ").map { $0.trimmingCharacters(in: .whitespaces) }; guard names.count == 2 else { return nil }
                for (i, name) in names.enumerated() {
                    guard let p = findApp(name, true) else { return "I can't find an app called \(name)." }
                    NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: p), configuration: .init()) { a, _ in guard let a else { return }; var tries = 0; func go() { tries += 1; if !put(a, i == 0 ? "left" : "right"), tries < 30 { later(0.3, go) } }; later(0.4, go) }
                }
                return "\(names[0].capitalized) on the left, \(names[1].capitalized) on the right."
            }
            guard let a = front else { return "Click the window you mean first, then ask me again." }; return put(a, x) ? (x == "max" ? "Made it as big as the screen." : "Moved it to the \(x).") : "That window won't let me move it."
        default: return nil
        }
    }
    static let noScreen = "macOS needs your OK to see the screen. Open System Settings, Privacy & Security, Screen & System Audio Recording, switch on SARATHI, then ask me again."
    private static func stamp() -> String { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"; return f.string(from: Date()) }

    // MARK: recording the screen

    private static var film: Process?, filmed: URL?
    static var recording: Bool { film?.isRunning == true }
    static func startRecording(_ seconds: Int, to: URL? = nil) -> String {
        if recording { return "I'm already recording. Say “stop recording” when you're done." }
        if !CGPreflightScreenCaptureAccess() { CGRequestScreenCaptureAccess(); return noScreen }
        let f = to ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop/Screen recording \(stamp()).mov"), p = Process(); p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture"); p.arguments = ["-x", "-v", "-k"] + (seconds > 0 ? ["-V\(seconds)"] : []) + [f.path]
        p.standardInput = Pipe()   // without this it stops at once, because it takes any key as "stop"
        p.terminationHandler = { _ in DispatchQueue.main.async { film = nil; if FileManager.default.fileExists(atPath: f.path) { say("Your screen recording is on the Desktop."); if to == nil { NSWorkspace.shared.activateFileViewerSelecting([f]) } } else { say("The recording didn't save. " + noScreen) } } }
        aside(); do { try p.run() } catch { return "The recording didn't start." }; film = p; filmed = f
        return seconds > 0 ? "Recording your screen for \(seconds < 120 ? "\(seconds) seconds" : "\(seconds / 60) minutes")." : "Recording your screen. Say “stop recording” when you're done."
    }
    static func stopRecording() -> String { guard let p = film, p.isRunning else { return "I'm not recording." }; p.interrupt(); return "Stopped. Saving it on your Desktop." }
}

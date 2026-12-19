import Foundation

/// AppleScript sources used to read and control players. Results are flat strings
/// split by ASCII unit (field) and record separators, parsed by the parsers in this module.
public enum MediaScripts {
    public static let fieldSeparator = "\u{1F}"
    public static let recordSeparator = "\u{1E}"

    public static let spotifyBundleID = "com.spotify.client"
    public static let chromeBundleID = "com.google.Chrome"

    /// Returns "" when Spotify is not running, so polling never launches it.
    public static let spotifyRead = """
    if application id "com.spotify.client" is not running then return ""
    tell application id "com.spotify.client"
        if player state is stopped then return "stopped"
        set sep to ASCII character 31
        set t to current track
        return (player state as text) & sep & (name of t) & sep & (artist of t) & sep & (album of t) & sep & (artwork url of t) & sep & (player position as text) & sep & ((duration of t) as text) & sep & (shuffling as text)
    end tell
    """

    /// Seconds written with a dot and one decimal whatever the locale, never negative.
    static func seconds(_ value: TimeInterval) -> String {
        String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), max(0, value.isFinite ? value : 0))
    }

    public static func spotifyCommand(_ command: MediaCommand) -> String {
        let verb: String
        switch command {
        case .playPause: verb = "playpause"
        case .next: verb = "next track"
        case .previous: verb = "previous track"
        case .seek(let to): verb = "set player position to \(seconds(to))"
        case .toggleShuffle: verb = "set shuffling to not shuffling"
        case .like: verb = "playpause"  // not supported; callers check `supports` first
        }
        return "tell application id \"com.spotify.client\" to \(verb)"
    }

    /// JavaScript run inside a YouTube or Spotify Web tab; returns JSON or throws if scripting is blocked.
    /// Spotify's page loops muted "Canvas" videos, so there the media session and the play button
    /// say whether music plays, and the times come from the player bar's text.
    static let youtubeProbeJS = """
    (function(){var ms=navigator.mediaSession;var m=ms&&ms.metadata;\
    var art=m&&m.artwork&&m.artwork.length?m.artwork[m.artwork.length-1].src:'';\
    if(location.host==='open.spotify.com'){var ps=ms?ms.playbackState:'none';\
    var b=document.querySelector('[data-testid=control-button-playpause]');\
    var t=function(id){var e=document.querySelector('[data-testid='+id+']');return e?e.textContent:'';};\
    return JSON.stringify({playing:(ps&&ps!=='none')?ps==='playing':!!(b&&b.getAttribute('aria-label')==='Pause'),\
    positionText:t('playback-position'),durationText:t('playback-duration'),\
    title:m?m.title:'',artist:m?m.artist:'',artwork:art});}\
    var v=document.querySelector('video');\
    return JSON.stringify({playing:!!(v&&!v.paused),position:v?v.currentTime:0,duration:v?v.duration:0,\
    title:m?m.title:'',artist:m?m.artist:'',artwork:art});})()
    """

    /// Lists every YouTube and Spotify Web tab: windowID, tabID, URL, title, probe JSON ("" when JS is blocked).
    public static let chromeRead = """
    if application id "com.google.Chrome" is not running then return ""
    set fs to ASCII character 31
    set rs to ASCII character 30
    set out to {}
    tell application id "com.google.Chrome"
        repeat with w in windows
            -- One request for all of a window's addresses; only matching tabs get more requests.
            set urls to URL of every tab of w
            repeat with j from 1 to count of urls
                set u to item j of urls
                if u contains "youtube.com/watch" or u contains "music.youtube.com" or u starts with "https://open.spotify.com" then
                    set t to tab j of w
                    set probe to ""
                    try
                        set probe to execute t javascript "\(youtubeProbeJS.replacingOccurrences(of: "\"", with: "\\\""))"
                    end try
                    set end of out to ((id of w) as text) & fs & ((id of t) as text) & fs & my clean(u) & fs & my clean(title of t) & fs & probe
                end if
            end repeat
        end repeat
    end tell
    set AppleScript's text item delimiters to rs
    return out as text

    -- Page titles are written by websites: drop the separator characters so they can't fake records.
    on clean(t)
        set saved to AppleScript's text item delimiters
        repeat with c in {ASCII character 30, ASCII character 31}
            set AppleScript's text item delimiters to c
            set parts to text items of (t as text)
            set AppleScript's text item delimiters to " "
            set t to parts as text
        end repeat
        set AppleScript's text item delimiters to saved
        return t
    end clean
    """

    public static func chromeCommand(_ command: MediaCommand, tab: ChromeTab,
                                     source: PlaybackSource = .youtube) -> String {
        let js = source == .spotifyWeb ? spotifyWebJS(command) : youtubeJS(command)
        return """
        tell application id "com.google.Chrome"
            execute (tab id \(tab.tabID) of window id \(tab.windowID)) javascript "\(js)"
        end tell
        """
    }

    /// Clicks the web player's own buttons; other commands are not offered for it.
    static func spotifyWebJS(_ command: MediaCommand) -> String {
        let button: String
        switch command {
        case .playPause: button = "control-button-playpause"
        case .next: button = "control-button-skip-forward"
        case .previous: button = "control-button-skip-back"
        case .seek, .like, .toggleShuffle: return ""
        }
        return "var b=document.querySelector('[data-testid=\(button)]');if(b)b.click();"
    }

    static func youtubeJS(_ command: MediaCommand) -> String {
        let js: String
        switch command {
        case .playPause:
            js = "var v=document.querySelector('video');if(v){v.paused?v.play():v.pause();}"
        case .next:
            js = "var b=document.querySelector('.ytp-next-button, .next-button');if(b)b.click();"
        case .previous:
            js = "var b=document.querySelector('.previous-button');if(b){b.click();}else{history.back();}"
        case .seek(let to):
            js = "var v=document.querySelector('video');if(v){v.currentTime=\(seconds(to));}"
        case .like:
            js = "var b=document.querySelector('like-button-view-model button, #like-button button, ytmusic-like-button-renderer #button-shape-like button');if(b)b.click();"
        case .toggleShuffle:
            js = ""
        }
        return js
    }
}

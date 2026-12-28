<p align="center">
  <img src="docs/icon.png" width="120" alt="NotchHub icon">
</p>

<h1 align="center">NotchHub</h1>

<p align="center">
  <b>Turn the MacBook notch into your command center.</b><br>
  Your meetings, your music, your tasks, your Mac, Claude Code and GitHub, one hover away.
</p>

<p align="center">
  <a href="https://github.com/AhmedMostafaElsisy/notch-hub/releases/latest"><img src="https://img.shields.io/github/v/release/AhmedMostafaElsisy/notch-hub?style=for-the-badge&label=Download&color=7c5cff" alt="Download"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-111?style=for-the-badge&logo=apple&logoColor=white" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Swift-SwiftUI-F05138?style=for-the-badge&logo=swift&logoColor=white" alt="Swift">
  <img src="https://img.shields.io/badge/license-MIT-2ea44f?style=for-the-badge" alt="MIT license">
</p>

<p align="center">
  <a href="docs/media/NotchHub-demo.mp4"><img src="docs/media/NotchHub-demo.gif" alt="NotchHub demo: clicking the notch does nothing, then it opens a panel with GitHub reviews, Claude Code, system stats, calendar and tasks" width="400"></a>
</p>

<p align="center"><sub>Hover the notch and the panel drops down. Move away and it tucks back in. ▶️ <a href="docs/media/NotchHub-demo.mp4">Watch with sound</a></sub></p>

---

## ✨ Why NotchHub

The notch sits in the middle of your screen doing nothing. NotchHub puts the things you check fifty times a day there:
*when's my next call?*, *what's playing?*, *what's left today?*, *is CI green?*, *is Claude waiting for me?*

- 🪶 **Native and light.** Swift and SwiftUI, no Electron, no web views. It barely touches your CPU: about 0.3% with the panel closed.
- 🔒 **Private.** No account, no analytics, no server. Everything stays on your Mac.
- 🆓 **Free and open source.** Including a storage cleaner that most apps charge for.

## 🗓️ Today page

<p align="center">
  <img src="docs/screenshots/today.png" alt="NotchHub Today page: calendar with the next meeting, Now Playing with album cover, and today's tasks" width="900">
</p>

<table>
<tr>
<td width="50%" valign="top">

### Calendar
- **Up next** card: what's next, in how long, on which app, with a big **Join** button
- **Later today** with each calendar's colour, plus a timeline of your whole day
- **Week** view with every day at a glance
- Works with every calendar in the Mac Calendar app: Google, iCloud, Exchange, Outlook
- One-click Join for **Google Meet, Zoom and Teams**: click any meeting to join it
- A **refresh** button to sync your calendar accounts now
- The closed notch shows your next meeting's time

</td>
<td width="50%" valign="top">

### Meeting countdown & jingle
- A countdown appears beside the notch 10 minutes before a call
- Turns red in the final seconds, then shows **Live**
- An optional **jingle** that ends exactly as the call starts, so you're never late
- Ships with an original chime; add your own `.mp3` or `.m4a`
- Snooze, quiet hours and work-hours-only; the bell tells you when (and why) it's silent

</td>
</tr>
<tr>
<td valign="top">

### Now Playing
- **Spotify** (the app or the web player) and **YouTube / YouTube Music** in Chrome
- Lots of tabs open? Pick exactly which player or YouTube tab to control, or leave it on **Auto**
- The album cover fills the card, controls sit on a soft blur
- Play, pause, next, previous, seek, shuffle, like
- Mac volume and mute built in

</td>
<td valign="top">

### Tasks
- A simple list for today: add, tick off, drag to reorder
- Unfinished tasks carry over to tomorrow
- **Focus timer** (15, 25 or 50 min) that counts down in the notch

</td>
</tr>
</table>

<p align="center">
  <img src="docs/screenshots/week.png" alt="Week view of the calendar" width="900">
</p>

## 💼 Work page

<p align="center">
  <img src="docs/screenshots/work.png" alt="NotchHub Work page: system rings, Claude Code sessions and GitHub reviews" width="900">
</p>

<table>
<tr>
<td width="33%" valign="top">

### System
- CPU, memory and disk as rings
- CPU graph, battery, network speed
- The app using the most CPU, with **Quit**
- **Clean up storage**: clears caches that rebuild themselves (app caches, Xcode DerivedData, Simulator, Gradle, npm, logs). Shows sizes first and only deletes after you confirm.

</td>
<td width="33%" valign="top">

### Claude Code
- Every Claude Code session: working, done, **needs approval** or **has a question**
- The notch lights up with a sound when one needs you
- **Allow / Deny** permission requests right from the notch
- **Open** jumps to the session's terminal or editor

</td>
<td width="33%" valign="top">

### GitHub
- PRs waiting for **your review**
- **Your PRs** with CI and review status
- Latest **Actions** runs for repos you pick
- **Approve, merge, re-run** failed jobs from the panel
- Alerts for new review requests and failed CI

</td>
</tr>
</table>

### When the panel is closed

<p align="center">
  <img src="docs/screenshots/closed.png" alt="The closed notch showing album art on the left, and Claude and sound bars on the right" width="600">
</p>

The notch stays quiet but useful: the meeting countdown, your next meeting, the cover of what's playing,
the focus timer, open tasks, and an orange ✦ when Claude needs you.

Short alerts slide out beside it too: **Charging** and **Fully charged**, a red **Low battery** at 20% and 10%,
your **AirPods or headphones** connecting (with their battery when macOS reports it), and the new song when the track changes.

---

## 🚀 Install

**One command** (Apple Silicon, macOS 14 or later). Paste it in Terminal:

```bash
curl -fsSL https://raw.githubusercontent.com/AhmedMostafaElsisy/notch-hub/main/Scripts/install.sh | bash
```

It downloads the latest release, checks it against GitHub's SHA-256, and puts NotchHub in Applications. No password needed.
Run it again to update; your settings and tasks are kept. You can [read the script](Scripts/install.sh) first.

**Or by hand:**

1. **[Download the latest .dmg](https://github.com/AhmedMostafaElsisy/notch-hub/releases/latest)**
2. Open it and drag **NotchHub** onto **Applications**.
3. Open NotchHub. It isn't notarized by Apple yet, so macOS blocks it the first time. Either:
   - open **System Settings → Privacy & Security**, scroll down and click **Open Anyway**, or
   - run this once in Terminal:
     ```bash
     xattr -dr com.apple.quarantine /Applications/NotchHub.app
     ```
4. Hover the notch. 🎉

Turn on **Start at login** in Settings → General so it's always there.
No notch? It still works: the panel drops from the top centre of your main screen.

### First-run permissions

macOS asks once for each, only when you use that feature.

| Feature | macOS asks for | Why |
|---|---|---|
| Calendar | Calendars | To read your events. Click **Connect Calendar** in the card. |
| Spotify / YouTube | Automation for Spotify and Google Chrome | To read the track and send play, pause, next. |
| YouTube & Spotify Web controls | Chrome → View → Developer → **Allow JavaScript from Apple Events** | Without it you only see the tab title. |

> **Google Calendar not showing?** Add your Google account in **System Settings → Internet Accounts** and turn on Calendars.

## 🔌 Connect Claude Code and GitHub

<details>
<summary><b>Claude Code</b> (one click)</summary>

<br>

In the **Claude Code** card, click **Set up**. NotchHub adds a few hooks to `~/.claude/settings.json`,
keeps all your other settings and hooks, and saves a backup as `settings.json.notchhub-backup`.
Start a new Claude Code session and it shows up.

- The hooks talk to NotchHub over a private socket only your user account can open. If NotchHub isn't running,
  they do nothing and Claude Code carries on as usual.
- **Allow / Deny:** the notch waits up to 30 seconds for your click; otherwise Claude shows its own prompt.
  Only a click in NotchHub can answer.
- Remove the hooks any time from the `…` menu in the card. After an upgrade, click **Update** if it appears.
- Try it without real sessions: `Scripts/demo-claude.sh` (and `Scripts/demo-claude.sh clear` after).

</details>

<details>
<summary><b>GitHub</b> (nothing to do if you use the <code>gh</code> CLI)</summary>

<br>

If you've run `gh auth login`, NotchHub uses that. Otherwise paste a personal access token in the GitHub card
(scopes `repo` and `read:org`); it's stored in the macOS Keychain.

Use `…` → **Choose repos** to pick the repos to follow; that filters Reviews, My PRs, Actions and alerts.
Approve and Merge only apply to the exact commit you saw, so code pushed after you looked can't slip through.

</details>

## ⚙️ Settings

Open from the `…` menu in the panel or the menu bar icon.

The **Overview** shows every feature with its live status (meetings today, Claude sessions, your GitHub account, free space),
and puts anything that needs you first, in orange. The sidebar has a page for each:

- **General:** start at login
- **Notch alerts:** battery, headphones and song-change alerts on or off
- **Pages:** put each section on Today, Work, or hide it. A page shows up to 4 cards; swipe or click the arrow for the rest. Hover a card and click ✕ to hide it, and bring it back from the `…` menu
- **Calendar:** connect, refresh, and the Google account tip
- **Meeting jingle:** sound, preview, add your own, snooze, quiet hours, work hours and days
- **Claude Code:** set up, update or remove the hooks
- **GitHub:** sign-in and a searchable list of repos to watch
- **Storage:** free space and the cache cleaner

## 🔒 Privacy

No account, no analytics, no server. NotchHub only goes online to talk to GitHub, with your own login.
Your data lives in `~/Library/Application Support/NotchHub/`.

## ❓ FAQ

<details>
<summary><b>Does it work without a notch?</b></summary>
<br>Yes. On a Mac without a notch, the panel drops from the top centre of the main screen. With an external display attached to a MacBook, it stays on the MacBook's notch.
</details>

<details>
<summary><b>Does it slow my Mac down?</b></summary>
<br>No. It's a native app that checks things on a timer (every few seconds for system stats, every minute for GitHub) and sleeps the rest of the time.
</details>

<details>
<summary><b>Is the storage cleaner safe?</b></summary>
<br>It only offers caches that apps and tools rebuild on their own. It shows every item and its size first, skips caches of apps that are open, never touches documents, projects or Xcode archives, and deletes nothing until you confirm.
</details>

<details>
<summary><b>Why does macOS say it can't check the app?</b></summary>
<br>The app isn't notarized by Apple yet (that needs a paid developer account). Use <b>Open Anyway</b> or the <code>xattr</code> command from Install. You can also build it yourself from source.
</details>

<details>
<summary><b>Apple Music? Other browsers?</b></summary>
<br>Not yet. The Spotify app, plus YouTube, YouTube Music and the Spotify web player in Chrome, are supported today. Pull requests are welcome.
</details>

## 🛠️ Build from source

You need Xcode 16+ (or the Swift toolchain) on macOS 14+.

```bash
git clone https://github.com/AhmedMostafaElsisy/notch-hub.git
cd notch-hub
swift test                  # run the test suite
Scripts/bundle.sh debug     # build build/NotchHub.app
open build/NotchHub.app
```

**Demo mode** fills every section with made-up data, handy for trying the app or taking screenshots.
It doesn't read your calendar, music, Claude Code or GitHub:

```bash
open --env NOTCHHUB_DEMO=1 --env NOTCHHUB_PIN_OPEN=1 build/NotchHub.app
```

<details>
<summary>More for developers</summary>

<br>

- `Scripts/make-dmg.sh` builds a release app and `build/NotchHub-<version>.dmg` (signed ad hoc).
- `Scripts/bundle.sh` signs with your first "Apple Development" certificate if you have one, so macOS keeps
  permissions across rebuilds. Pick one with `NOTCHHUB_SIGN_IDENTITY` or a SHA-1 in `.signing-identity` (git-ignored).
- The icon is rendered by `Scripts/make-icon.py` (needs Blender), the built-in chime by `Scripts/make-chime.py`.

| Variable | Effect |
|---|---|
| `NOTCHHUB_DEMO=1` | Made-up sample data in every section. |
| `NOTCHHUB_PIN_OPEN=1` | Keep the panel open. |
| `NOTCHHUB_PAGE=Today` / `Work` | Open on that page. |
| `NOTCHHUB_CALENDAR_RANGE=week` | Open the calendar on Week. |
| `NOTCHHUB_DATA_DIR=<folder>` | Use another folder for tasks, jingles and the Claude socket. |
| `NOTCHHUB_CLEANUP_HOME=<folder>` | Point Clean up at a fake home folder. |
| `NOTCHHUB_OPEN_SETTINGS=1` | Open Settings at launch. |
| `NOTCHHUB_SETTINGS_TAB=github` | Open Settings on that page (`overview`, `alerts`, `calendar`, `jingle`, `claude`, `github`, `storage`…). |
| `NOTCHHUB_TRY_PEEK=charging` | Show a sample alert (`charging`, `full`, `low`, `airpods`, `headphones`). |
| `CLAUDE_CONFIG_DIR=<folder>` | Use another Claude Code settings folder. |

```
Sources/NotchHubCore/   Pure logic (calendar, countdown, media, GitHub, Claude hooks, tasks…), fully tested
Sources/NotchHub/       The app: notch window, SwiftUI views, system integrations
Tests/                  Swift Testing suites for NotchHubCore
Scripts/                Build, .dmg, icon, chime and demo scripts
Resources/              App icon and the built-in chime
```

</details>

## 🤝 Contributing

Ideas, issues and pull requests are welcome. For logic changes, add tests in `Tests/` and run `swift test`.
If NotchHub is useful to you, a ⭐ helps others find it.

## 📄 License

[MIT](LICENSE) © 2026 Ahmed Mostafa.
The notch window approach is adapted from [Agent Isle](https://github.com/DevLab-Technologies/agent-isle) (MIT);
see [THIRD_PARTY_NOTICES](THIRD_PARTY_NOTICES).

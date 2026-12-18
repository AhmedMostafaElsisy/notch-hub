<p align="center">
  <img src="docs/icon.png" width="128" alt="NotchHub icon">
</p>

<h1 align="center">NotchHub</h1>

<p align="center">
  Your day, your music, your Mac and your work, in the MacBook notch.<br>
  A small native macOS app. Hover the notch and a dark panel drops down.
</p>

<p align="center">
  <a href="https://github.com/AhmedMostafaElsisy/notch-hub/releases/latest"><b>Download the latest .dmg</b></a>
  · macOS 14 Sonoma or later · Free and open source (MIT)
</p>

---

## What it does

The panel has two pages. Switch with **Today / Work** at the top right, or swipe left and right with two fingers.

### Today

| | |
|---|---|
| **Calendar** | Today or this week, from every calendar in the Mac Calendar app (Google, iCloud, Exchange…). One-click **Join** for Google Meet, Zoom and Teams. A day bar shows where you are: "Free until 4:40 PM · Standup in 1 h 20 m". |
| **Meeting countdown** | In the last 10 minutes before a call, a countdown appears beside the notch. It turns red in the final 10 seconds and shows "Live" when the call starts. |
| **Jingle** | A short sound that ends exactly as your call starts, so you're never late. Ships with an original countdown chime; add your own `.mp3` or `.m4a`. Snooze it, set quiet hours, or limit it to work hours. |
| **Now Playing** | Spotify, and YouTube or YouTube Music in Chrome. The album cover fills the card, with play/pause, next, previous, seek, shuffle (Spotify), like (YouTube) and the Mac's volume on its blurred bottom. |
| **Tasks** | A list for today. Add, tick off, drag to reorder. Unfinished tasks carry over to tomorrow. A focus timer (15, 25 or 50 min) counts down beside the notch. |

### Work

| | |
|---|---|
| **System** | CPU, memory and disk as rings, a CPU graph, battery, network speed, and the app using the most CPU with a Quit button. |
| **Clean up storage** | Frees space by clearing caches that rebuild themselves: app caches, Xcode DerivedData, iOS device support, Simulator, Gradle, npm and logs. Shows each size first, skips caches of open apps, and deletes only after you confirm with a click. |
| **Claude Code** | Every Claude Code session: working, done, needs approval or has a question. When one needs you, the notch lights up with a sound. You can **Allow** or **Deny** a permission request right from the notch. |
| **GitHub** | PRs waiting for your review, your own PRs with CI and review status, and the latest Actions runs of repos you pick. Approve, merge or re-run failed jobs from the panel. Alerts for new review requests and failed CI. |

When the panel is closed, the notch shows what matters next: the countdown, your next meeting, the
cover of what's playing, a focus timer, open tasks, or an orange dot when Claude needs you.

## Install

1. Download **NotchHub-x.y.z.dmg** from [Releases](https://github.com/AhmedMostafaElsisy/notch-hub/releases/latest).
2. Open it and drag **NotchHub** onto **Applications**.
3. Open NotchHub from Applications. The app isn't notarized by Apple, so macOS blocks it the first time:
   - Open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway** next to NotchHub.
   - Or, in Terminal: `xattr -dr com.apple.quarantine /Applications/NotchHub.app`
4. Hover the notch. NotchHub also puts a small icon in the menu bar with **Settings…** and **Quit**.

To start it with your Mac, turn on **Start at login** in Settings → General.

### First-run permissions

macOS asks for each one the first time it's needed. Everything stays on your Mac.

| Feature | macOS asks for | Why |
|---|---|---|
| Calendar | Calendars | To read your events. Click **Connect Calendar** in the Calendar card. |
| Spotify / YouTube | Automation (Spotify, Google Chrome) | To read the current track and send play, pause, next. |
| YouTube controls | Chrome → View → Developer → **Allow JavaScript from Apple Events** | Without it you only see the tab title. |

No calendar from Google? Add your Google account in **System Settings → Internet Accounts** and turn on Calendars.

## Set up the integrations

### Claude Code

In the **Claude Code** card, click **Set up**. NotchHub adds a few hooks to `~/.claude/settings.json`.
Your other settings and hooks are kept, and a backup is saved as `settings.json.notchhub-backup`.
Start a new Claude Code session and it appears in the card.

- The hooks talk to NotchHub over a private socket (`~/Library/Application Support/NotchHub/hook.sock`)
  that only your account can open. If NotchHub isn't running, they do nothing and Claude Code carries on as usual.
- **Allow / Deny from the notch:** when Claude asks for permission, the notch waits up to 30 seconds for
  your click. If you don't answer, or you're already looking at that terminal, Claude shows its own dialog.
  Nothing but a click in NotchHub can answer.
- Remove the hooks any time from the `…` menu in the card. If NotchHub shows **Update**, click it after upgrading.
- Want to see it without real sessions? Run `Scripts/demo-claude.sh` (and `Scripts/demo-claude.sh clear` after).

### GitHub

If you use the [GitHub CLI](https://cli.github.com) and have run `gh auth login`, there's nothing to do.
Otherwise paste a personal access token in the GitHub card (scopes `repo` and `read:org`). It's stored in
the macOS Keychain.

Use `…` → **Choose repos** to pick which repos to follow. Picked repos limit Reviews, My PRs, Actions and
alerts. With none picked, Reviews and My PRs cover all your repos. Approve and Merge apply only to the commit
you saw, so code pushed after you looked can't be approved or merged by accident.

## Settings

Open from the `…` menu in the panel or the menu bar icon.

- **General:** start at login.
- **Jingle:** pick a sound, preview it, add your own, snooze, quiet hours, work hours and days.
- **Layout:** put each section on Today, Work, or hide it.

## Privacy

NotchHub has no account, no analytics and no server. Everything it reads stays on your Mac. It only talks to
the internet for GitHub (api.github.com, with your own login). Your data lives in
`~/Library/Application Support/NotchHub/` (tasks, your own jingles, Claude sessions).

## Build from source

You need Xcode 16 or later (or the Swift toolchain) on macOS 14+.

```bash
git clone https://github.com/AhmedMostafaElsisy/notch-hub.git
cd notch-hub
swift test                      # runs the test suite
Scripts/bundle.sh debug         # builds build/NotchHub.app
open build/NotchHub.app
```

- `Scripts/make-dmg.sh` builds a release app and `build/NotchHub-<version>.dmg`. Shared builds are signed ad hoc.
- `Scripts/bundle.sh` signs with your first "Apple Development" certificate if you have one (free with any
  Apple ID in Xcode → Settings → Accounts), so macOS keeps permissions across rebuilds. Otherwise it signs
  ad hoc. To pick a certificate, set `NOTCHHUB_SIGN_IDENTITY` or put its SHA-1 in `.signing-identity` (ignored by git).
- The icon is drawn by `Scripts/make-icon.swift` and the built-in chime by `Scripts/make-chime.py`.

Handy while developing:

| Variable | Effect |
|---|---|
| `NOTCHHUB_PIN_OPEN=1` | Keep the panel open. |
| `NOTCHHUB_PAGE=Today` or `Work` | Open on that page. |
| `NOTCHHUB_DATA_DIR=<folder>` | Use another folder for tasks, jingles and the Claude socket. |
| `NOTCHHUB_CLEANUP_HOME=<folder>` | Point Clean up at a fake home folder, so real caches are never touched. |
| `NOTCHHUB_OPEN_SETTINGS=1` | Open Settings at launch. |
| `CLAUDE_CONFIG_DIR=<folder>` | Use another Claude Code settings folder. |

For example: `open --env NOTCHHUB_PIN_OPEN=1 --env NOTCHHUB_PAGE=Work build/NotchHub.app`

### Project layout

```
Sources/NotchHubCore/   Pure logic (calendar, countdown, media parsing, GitHub, Claude hooks, tasks…), fully tested
Sources/NotchHub/       The app: notch window, SwiftUI views, system integrations
Tests/                  Swift Testing suites for NotchHubCore
Scripts/                Build, .dmg, icon, chime and Claude demo scripts
Resources/              App icon and the built-in jingle
```

## Contributing

Issues and pull requests are welcome. Please add or update tests in `Tests/` for logic changes and run
`swift test` before opening a PR.

## License

[MIT](LICENSE) © 2026 Ahmed Mostafa.

The notch window and geometry approach is adapted from [Agent Isle](https://github.com/DevLab-Technologies/agent-isle)
(MIT); see [THIRD_PARTY_NOTICES](THIRD_PARTY_NOTICES).

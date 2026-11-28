# Cadence

A small habit app for your Mac. Add the things you want to do every day and a time each one
should be done by. If a habit isn't checked off by then, Cadence reminds you, and keeps
reminding you until it's done.

It lives in your menu bar (like Margin) and also has a full window.

Website: <https://parth-koshta.github.io/cadence/>

## Install

You need Apple's free command-line tools. If you've never installed them, run this once:

```bash
xcode-select --install
```

Then, from this folder:

```bash
./build.sh
```

This compiles the app, puts **Cadence.app** in `/Applications`, and opens it. Click **Allow**
when macOS asks about notifications.

If you change the code yourself, run `./build.sh` again. It replaces the installed copy.

## Updates

Cadence comes in numbered releases (v0.1.0, v0.2.0, …; see the repository's Releases page).
Once a day it asks GitHub whether a newer one is out. When there is one, the menu bar panel and
Settings say so, with an **Install…** button that opens Terminal and runs `./update.sh`.

Or run it yourself, from this folder:

```bash
./update.sh
```

It shows what's in the newest release and asks. Then it gets exactly that (fast-forward only),
rebuilds Cadence and reopens it. If the new version doesn't build, it goes back to the one you
had. It never touches your habits. `./update.sh --check` only shows what's new. Settings shows
which version you have.

The daily check is a `git fetch` of this folder, the same as updating by hand: GitHub sees your
Mac's IP address and nothing about your habits. Cadence never installs anything by itself.
Turn the check off in Settings → Updates.

## Using it

**Menu bar.** The icon shows how many habits are left today. Click it to see today's list.
Click a habit to check it off. The icon changes to ⚠︎ when something is overdue and to ✓ when
you're done for the day.

**Window.** Use *Open Cadence* (or the Dock icon) for:
- **Today**: today's habits with progress
- **Habits**: every habit, with current and best streak, your last-30-days rate, and a 12-week
  history grid. Click a past day to fix a missed check-off.
- **Settings**: open at login, notification status, test reminder, where your data lives,
  your version and updates

**Adding a habit.** Press ⌘N, or click *Add habit*. Each habit has:
- a name and an emoji
- **Complete by**: the time it should be done by
- **Repeat on**: which days of the week
- **Heads-up before** (optional): a nudge before the deadline
- **If not done, remind again**: every 15 minutes, 30 minutes or hour until you check it off
  (up to 6 more times, and never past midnight)

## How reminders work

- At the deadline, if a habit isn't done, you get a notification with **Mark done** and
  **Snooze 15 min** buttons.
- Reminders are handed to macOS up to three days ahead, so they still arrive when Cadence is
  closed. Checking a habit off cancels its remaining reminders for that day.
- Cadence asks macOS to show reminders as **Alerts**, which stay on screen until you act on
  them. If yours disappear on their own, open System Settings → Notifications → Cadence and
  set the style to **Persistent** (called **Alerts** on older macOS).
- The Dock icon shows a red badge with the number of overdue habits.

## Your data

Everything stays on your Mac, in one file:

```
~/Library/Application Support/Cadence/habits.json
```

Copy that file to back up your habits and history. Cadence never sends it anywhere: the only
thing it asks the internet is whether a new version is out ([Updates](#updates)).

## Uninstall

Quit Cadence from the ⋯ menu in its menu bar panel, then delete `/Applications/Cadence.app`
(and the folder above if you want to delete your history too).

## Project layout

```
Package.swift                  Swift package (macOS 13+)
docs/                          the website (GitHub Pages, published by .github/workflows/website.yml)
build.sh                       build → package → sign → install (stamps the version into the app)
update.sh                      get the newest release, rebuild, reinstall
Resources/Info.plist           app bundle settings
Resources/AppIcon.png          app icon (converted to .icns by build.sh)
Sources/Cadence/
  CadenceApp.swift             app entry: main window + menu bar item
  Models.swift                 Habit, streaks, schedule
  HabitStore.swift             saving, today's status, keeping reminders in sync
  ReminderScheduler.swift      notifications, Mark done / Snooze actions
  Updates.swift                the version, and the daily check for a newer release
  Views/                       menu bar panel, main window, editor, history grid, settings
```

## Releasing

Pushing to main doesn't reach anyone; a release does. `./update.sh` and the in-app check offer
the newest release to everyone, so only release from a commit you're happy with:

1. Main on GitHub is the commit to release.
2. Pick the version, `vMAJOR.MINOR.PATCH`, higher than the last (`git tag --list 'v*'`). A fix is
   the next patch; new features are the next minor.
3. Write the notes: what changed for people, in plain words
   (`git log --format=%s <last tag>..main` lists the changes).
4. `gh release create vX.Y.Z --target <full commit> --title vX.Y.Z --notes-file <notes>`. This makes
   the tag on GitHub.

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

To update after changing the code, run `./build.sh` again. It replaces the installed copy.

## Using it

**Menu bar.** The icon shows how many habits are left today. Click it to see today's list.
Click a habit to check it off. The icon changes to ⚠︎ when something is overdue and to ✓ when
you're done for the day.

**Window.** Use *Open Cadence* (or the Dock icon) for:
- **Today**: today's habits with progress
- **Habits**: every habit, with current and best streak, your last-30-days rate, and a 12-week
  history grid. Click a past day to fix a missed check-off.
- **Settings**: open at login, notification status, test reminder, where your data lives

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

Copy that file to back up your habits and history.

## Uninstall

Quit Cadence from the ⋯ menu in its menu bar panel, then delete `/Applications/Cadence.app`
(and the folder above if you want to delete your history too).

## Project layout

```
Package.swift                  Swift package (macOS 13+)
docs/                          the website (GitHub Pages, published by .github/workflows/website.yml)
build.sh                       build → package → sign → install
Resources/Info.plist           app bundle settings
Resources/AppIcon.png          app icon (converted to .icns by build.sh)
Sources/Cadence/
  CadenceApp.swift             app entry: main window + menu bar item
  Models.swift                 Habit, streaks, schedule
  HabitStore.swift             saving, today's status, keeping reminders in sync
  ReminderScheduler.swift      notifications, Mark done / Snooze actions
  Views/                       menu bar panel, main window, editor, history grid, settings
```

# Console

A tiny control panel for your Mac: one icon in the menu bar, one panel of cards. Native. Each feature is a module that describes its cards as data; the app draws them.

macOS 26+, Apple silicon, Swift 6.2, SwiftUI, no dependencies.

## Commands

```bash
scripts/build.sh                       # build, sign, install in /Applications, open
scripts/check.sh                       # what CI runs: changelog, README, format, build, tests
swift test --filter StimTests          # one suite
swift format -i -r Sources Tests       # format
scripts/icons.py                       # after adding a case to Icon.swift
assets/readme/make.sh                  # redraw the README's pictures from the app
```

Finish every change with `scripts/check.sh` passing.

## Map

```
Sources/
  Console/            The app
    App/              Entry point, updates, open at login
    Guide/            Points at the switch to turn on in System Settings
    Interface/        Panel, header, menu bar icon
      Pages/          Home, settings, a row's items
      Components/     Every reusable view
      Style/          Theme (all design tokens), backdrop, press and fade
  ConsoleKit/         What the app and features share
    Contract/         Utility, Card, Meter, Ranking, Notice, Status, Action
    Permissions/      Switch, Permission, PermissionRequest, Registration
    Support/          Icon, Glyph, Bytes, Command, Problem, Log
  Utilities/          One folder per feature
    Stim/             "Power": Utility (the feature), Helper (root daemon), Support (shared XPC)
    Hide/             "Interface": tweaks, autohiding, and ProtectionOverride
    Activity/         Memory, CPU, quitting apps
    Storage/          Disk space, and what can be cleared
Resources/            App icon, fonts, Info.plist
Tests/                What breaks quietly
docs/macos.md         macOS behavior we learned the hard way
docs/readme/          The README's pictures, drawn by assets/readme
assets/               Launch video and README pictures, and the code that makes them. Not part of the app
```

Dependencies go one way: `Console` → `Utilities` → `ConsoleKit`. Utilities never import the app or each other.

## Never

- Turn on Stim+, change sleep settings or switch Interface cards on someone's Mac without asking. They change real system settings
- Change system files, turn off SIP, use `sudo`, or add commands to the root helper
- Force quit another app, or send `SIGKILL`
- Write back a list that failed to read. You'd erase other apps' entries
- Delete anything the user didn't click, or that can't be proven safe
- Add a dependency, analytics, or a network request other than updates
- Commit keys, signing details, personal paths or real app data

## Adding things

**A card, reading or list:** add it where the utility builds `cards`, `meters` or `rankings`. Then follow **Keeping the README in sync**.

**A hidden setting** (`defaults write` and `killall`): add a static `Tweak` in `Hide/Tweak.swift`, and list it in `Hide.elements`. Saving and restoring the original is built in. For what macOS can already autohide, add a static `Autohide` instead.

**A feature:**
1. Make `Sources/Utilities/<Name>/` with a public `@MainActor @Observable` class conforming to `Utility`
2. Add its target in `Package.swift`, and to the `Console` target's dependencies
3. Add an instance to `Console.utilities`, in panel order
4. Follow **Keeping the README in sync**

**An icon:** add a case to `Icon` named after the [VS Icon](https://visual.systems/modules/icon), then run `scripts/icons.py`.

**A permission:** add it to `Permission`. Prefer `.picking`, which covers only the files needed. Never write a flow, wait or notice in a utility.

## Code

- **Use what's there first:** this repo, then macOS, then new code. Fix a shared part instead of working around it
- **`Switch`** holds every setting that outlives Console: saving, permission, errors, restarts. Never save an on/off state yourself. Stim is the exception; it ends when Console quits
- **`Problem`** is the only error text users see: short, casual, says what to do. Raw macOS errors go to `Log`
- **Cards show the truth.** Read the real state from macOS, whoever set it, and say who: "On by caffeinate"
- **Save originals before the first change** and restore exactly those
- **Only work while the panel is open,** off the main thread. Anything running longer needs a reason
- **One main type per file,** named after it; small private ones can sit beside it. Small files, shallow folders, no `Helpers` or `Utils`
- **Comments say why,** in plain words. One doc comment per type; skip what the code already says
- **Tests** use made-up settings, windows and folders, never real ones. Name them as sentences: `scrollingStopsPointing`

## Design

Native, monochrome, quiet. If a detail stands out, it's probably wrong.

- **Tokens only.** Every size, color, font and duration is in `Theme`. No raw numbers in views. Even values, multiples of 4 where possible
- **Reuse components.** Cards are `Tile`s, lists are `Row`s on a `RowCard`, buttons use `Press`. Extend one before adding another
- **Color** is only for a switch that's on and the menu bar badge
- **Surfaces** use `glass(_:in:)`. Raised ones are lighter than the panel, in light and dark. Liquid Glass is only for the header button; it washes out text
- **Corners** come from `Theme.Shape`. The panel's 16 matches macOS's own window shape; don't change it
- **Nothing jumps.** Same size while loading, busy, on and off. Lists reserve their rows
- **Motion:** hover uses `Motion.hover`. Text that changes uses `.textTransition(value)`
- **Lists** go largest first. A row's action replaces its value on hover; what can't be undone takes a second click
- **Type** is Geist, and Geist Mono for labels and live numbers. Set weight in `Theme.Typeface`; `.weight()` does nothing on these fonts

## Copy

Short, casual, sentence case, no full stop on labels. Say what it does for the user, not how it works.

| Yes | No |
| --- | --- |
| Display stays awake | Prevents display sleep assertion |
| Stim+ didn't answer | XPC connection timed out |
| Hide desktop items | Desktop |

## Commits

One short sentence saying what changed. One change per pull request.

## Changelog

When users would notice a change, add one bullet under **Unreleased** in `CHANGELOG.md`. It becomes the release notes. Every release bumps the middle number (1.1.0, then 1.2.0), never the last. So:

- Start with **Added**, **Improved**, **Changed**, **Fixed** or **Removed**
- One short line, for users, no full stop: `- Added switch to toggle menu bar visibility`
- Skip refactors, docs and tests. Merge bullets about the same thing

## Keeping the README in sync

The README is a landing page made of SVG pictures, drawn from the app's own sizes, colors, fonts and icons. Adding, renaming or removing a card isn't done until the README and changelog say so too.

- Name every card and reading in the feature picture's alt text. `scripts/check.sh` fails if one is missing
- Changed how a card looks or reads? Run `assets/readme/make.sh` and look at what changed in `docs/readme/`. Tokens and icons follow the app; cards' words, and the layout of a view you changed, are copied in `assets/readme/render.swift`
- The page's words and layout are in there too. Phones get their own layout, so check both, in light and dark
- GitHub allows no fonts, scripts or outside files in an SVG. Text is drawn as outlines and motion is CSS, only on two tiles, and still for people who prefer less
- Keep it short. The tiles show what Console is for, not every feature

## Releasing

Maintainers only: `scripts/release.sh` ships what's under Unreleased; `--dry-run` shows it first. Setup is at the top of the script. Installed copies update themselves once nothing is running, unless the user turned automatic updates off. `Updater` depends on the `Console.zip` name and the `v` tag prefix.

Changed `Updater`, or how Console quits? Before releasing, install a build signed with the release certificate and a version below the live one, and watch it update itself. A broken updater can't fix itself: everyone on it has to download Console again.

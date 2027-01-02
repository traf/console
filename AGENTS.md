# Console

A tiny control panel for your Mac: one icon in the menu bar, one panel of cards. Native. Each feature is a module that describes its cards as data; the app draws them.

This is a small monorepo. Everything people install lives in `apps/`:

- **`apps/mac`** is Console itself: macOS 26+, Apple silicon, Swift 6.2, SwiftUI, no dependencies
- **`apps/raycast`** is its Raycast extension: TypeScript. It only asks Console to toggle a card, so features belong in the Mac app
- **`apps/phone`** is Stim on a phone, mainly to turn Stim+ off while the lid is closed: plain JavaScript & CSS, and the Cloudflare Worker that joins a phone to its Mac

## Commands

```bash
scripts/build.sh                                       # build, sign, install in /Applications, open
scripts/check.sh                                       # what CI runs: changelog, README, Raycast, design, voice, format, build, tests
swift test --package-path apps/mac --filter StimTests  # one suite
swift format -i -r apps/mac/Sources apps/mac/Tests     # format
scripts/icons.py                                       # after adding a case to Icon.swift
scripts/raycast.py                                     # after adding, renaming or removing a card
scripts/phone.sh                                       # after changing Theme, a theme or an icon the phone uses
assets/readme/make.sh                                  # redraw the README's pictures from the app
npm --prefix apps/raycast install                      # once, for the two below
npm --prefix apps/raycast run dev                      # try the Raycast extension
npm --prefix apps/raycast run lint                     # check it
npm --prefix apps/phone run dev                        # try the phone app, after npm ci
```

Finish every change with `scripts/check.sh` passing.

## Map

```
apps/
  mac/                    Console itself
    Sources/
      Console/            The app
        App/              Entry point, updates, open at login, keyboard shortcut, AppleScript
        Phone/            Linking phones, the encrypted line to them, and what they may do
        Guide/            Points at the switch to turn on in System Settings
        Stage/            Live video growing from its card to the whole panel, and back
        Interface/        Panel, header, menu bar icon, the order of sections
          Pages/          Home, settings, a row's items
          Components/     Every reusable view
          Style/          Theme (all design tokens), backdrop, press and fade
      ConsoleKit/         What the app and features share
        Contract/         Utility, Card, Video, Meter, Ranking, Notice, Status, Action
        Permissions/      Switch, Permission, PermissionRequest, Registration
        Support/          Icon, Glyph, Bytes, Command, Problem, Processes, Log, Overlay, PrivateCall
      Utilities/          One folder per feature
        Stim/             "Power": Utility (the feature), Helper (root daemon), Support (shared XPC)
        Tools/            The mirror and the flashlight
        Hide/             "Interface": tweaks, autohiding, and ProtectionOverride
        Activity/         Memory, CPU, quitting apps & what they leave running
          Ports/          What runs on open ports, a peek at its page, and killing it
        Usage/            How much of your Claude & Codex plans is used, asked of their own tools
        Storage/          Disk space, and what can be cleared
    Resources/            App icon, accent color, fonts, Info.plist, the AppleScript dictionary
    Tests/                What breaks quietly
    macos.md              macOS behavior we learned the hard way
  raycast/                The Raycast extension: one command, which toggles a card through AppleScript
  phone/                  Stim on a phone
    web/                  The web app
    relay/                Passes messages between a phone and its Mac. It can't read them
scripts/                  Build, check and release. `panel.py` reads the cards from the code for the checks
assets/                   Not part of any app
  readme/                 The README's pictures, and the code that draws them
  videos/                 One folder per video, with the code that films it
    launch/               The launch video, and the laptop, light & synth they all share
    update-1/             What's new from 1.3 to 1.5
```

Dependencies go one way: `Console` → `Utilities` → `ConsoleKit`. Utilities never import the app or each other.

## Never

- Turn on Stim+, change sleep settings or switch Interface cards on someone's Mac without asking. They change real system settings
- Change system files, turn off SIP, use `sudo`, or add commands to the root helper
- Force quit another app, or send `SIGKILL`
- Write back a list that failed to read. You'd erase other apps' entries
- Delete anything the user didn't click, or that can't be proven safe
- Add a dependency to the app, analytics, or a network request other than updates, Peek, which only opens pages this Mac serves, and the relay, which is only called while a phone is linked or its code is up
- Let a phone do more than switch Stim & Stim+ (`Remote`), or send the relay anything that isn't encrypted, other than the hash a code is found by
- Record, save or send what the camera sees, or run it while the mirror is closed
- Commit keys, signing details, personal paths or real app data

## Adding things

**A card, reading or list:** add it where the utility builds `cards`, `meters` or `rankings`. Then follow **Keeping the README in sync**. Added, renamed or removed a card? Run `scripts/raycast.py` to give Raycast the same list.

**A peek at a page:** give the ranking's entry a `page`, and its row gets a Peek button that shows it in `PeekView`, with the row's own action. Only pages this Mac serves.

**Live video:** give the card a `Video`, and `Stage` opens it. Only the utility touches the camera.

**A hidden setting** (`defaults write` and `killall`): add a static `Tweak` in `Hide/Tweak.swift`, and list it in `Hide.elements`. Saving and restoring the original is built in. For what macOS can already autohide, add a static `Autohide` instead.

**A feature:**
1. Make `apps/mac/Sources/Utilities/<Name>/` with a public `@MainActor @Observable` class conforming to `Utility`
2. Add its target in `apps/mac/Package.swift`, and to the `Console` target's dependencies
3. Add an instance to `Console.utilities`, in panel order. Its name is what `SectionOrder` remembers its place by, and whether it's hidden, so renaming it moves it back and shows it
4. Follow **Keeping the README in sync**

**An app-wide option:** add a row to the section of `SettingsPage` it belongs in, one line, with its control on the right: a native switch, or `DropdownRow` for a few choices

**An app:** give it its own folder in `apps/`, with its own README and dependencies. Add it to the map above and its checks to `scripts/check.sh`.

**An icon:** add a case to `Icon` named after the [VS Icon](https://visual.systems/modules/icon), then run `scripts/icons.py`. It fetches every icon in two styles: `round-filled-radius-2-stroke-1.5`, and `square-filled-radius-0-stroke-1.5` for Mono. `Icon` picks by itself, and draws Dot's from the first. Never paste one in or mix styles. Only the logo is rounder, to match the app icon.

**A permission:** add it to `Permission`. Prefer `.picking`, which covers only the files needed. One that macOS guards for signed apps, like the camera, also goes in `Console.entitlements` and `Info.plist`. Never write a flow, wait or notice in a utility.

## Code

- **Use what's there first:** this repo, then macOS, then new code. Fix a shared part instead of working around it
- **`Switch`** holds every setting that outlives Console: saving, permission, errors, restarts. Never save an on/off state yourself. Stim is the exception; it ends when Console quits
- **`Problem`** is the only error text users see: what happened, then what to do. Raw macOS errors go to `Log`
- **Cards show the truth.** Read the real state from macOS, whoever set it, and say who: "On by caffeinate"
- **Save originals before the first change** and restore exactly those
- **Only work while the panel is open,** off the main thread. Anything running longer needs a reason
- **Private macOS calls** go through `PrivateCall`, and Console works without them
- **One main type per file,** named after it; small private ones can sit beside it. Small files, shallow folders, no `Helpers` or `Utils`
- **Comments say why,** in plain words. One doc comment per type; skip what the code already says
- **Tests** use made-up settings, windows and folders, never real ones. Name them as sentences: `scrollingStopsPointing`

## Design

Native, monochrome, quiet. If a detail stands out, it's probably wrong.

- **Tokens only.** Every size, color, font and duration is in `Theme`. No raw numbers in views. Even values, multiples of 4 where possible
- **Reuse components.** One of each, in `Components/`. Extend it before adding another. `scripts/design.py` fails on raw values, on a control made by hand, and on tokens and icons nothing uses

| For | Use |
| --- | --- |
| A page of the panel | `PageScroll`, so each keeps its own place |
| A section of any page | `PanelSection` |
| A card | `Tile` in a `CardGrid`; `CardTile` when it's a switch or opens something |
| A reading | `Meter`, drawn by `MeterTile`. Give it a `share` when it's part of a whole, and a `short` value if it's long |
| A list | `Row`s on a `RowCard`, split by `RowSeparator` |
| A row that does something | `RowButton`; `SwitchRow` and `DropdownRow` are built on it |
| A dropdown | `DropdownRow`, or `dropdown(_:choice:isOpen:mark:)` on anything else, with an enum that's a `DropdownChoice`. Never `Picker` or `Menu` |
| A switch | `CardSwitch`, or `miniSwitch()` for a picture of one |
| Any other button | `ActionButton`, `IconButton`, or a `Button` with `Press` |
| An icon | `Icon` with `square(_:)` |
| Something shown on hover | `hoverPopover(isShown:)`, or `InfoMark` for text. `NativePopover` when it stays up |
| A window over everything | `Overlay` |

- **Themes:** there are three, and `Look` is the one picked. **Glass**, the default, is rounded, with macOS's own switches. **Mono** is square and flat, switches too. **Dot** is flat, and draws icons, switches, lines and readings in dots with `DotMatrix`. Views take surfaces and corners from `@Environment(\.look)`, and only `Components/` lays things out differently. Check every change in all three, in light and dark
- **Color** is only for what's on, its picker in settings, and the menu bar badge. It comes from `toggleColor()`, never `.tint` of your own
- **Surfaces** use `glass(_:in:)`. In Glass, raised ones are lighter than the panel, in light and dark. In Mono and Dot, what's on is the lightest. What you type into is sunken: `look.well`. Liquid Glass is only for the header button; it washes out text
- **Corners** come from `Look`, or `Theme.Shape` for what's the same in all. The panel's 16 matches macOS's own window shape; don't change it
- **Cards are one column wide.** An odd one leaves a gap; never stretch it to fill the row
- **Nothing jumps.** Same size while loading, busy, on and off. Lists reserve their rows
- **Motion:** hover uses `Motion.hover`. Text that changes uses `.textTransition(value)`
- **Lists** go largest first. A row's action replaces its value on hover; what can't be undone takes a second click
- **Type** is Geist, and Geist Mono for labels and live numbers. Geist Pixel is only for Dot's readings; it's too faint any smaller. Set weight in `Theme.Typeface`; `.weight()` does nothing on these fonts

## Copy

For every word users see: the app, errors, the README, the changelog, Raycast and release notes.

**Name the feature, then say what it does.** Plain, specific words, and slightly technical beats cute. No slogans, jokes or filler. If a line could describe any app, rewrite it. This is the voice:

> + new tools section with quick mirror & flashlight
> + added reordering of sections in your console

- **Use the word people already use** for that feature: kill a port, quit an app, shut down a simulator, clear a cache
- **Labels and headings** name the thing: "Reorder sections". Sentence case, no full stop
- **Details** say what it does, in one line that fits its card, 24 characters at most
- **Errors** say what happened, then what to do: "Setting didn't change. Try again"
- **`&`** joins two nouns in a label, heading or changelog line. No em dashes or exclamation marks

| Yes | No | Why |
| --- | --- | --- |
| Live camera preview | Check how you look | Cute, and doesn't say what it is |
| Theming: Light, dark & toggle colors | Make it yours: Pick your theme | Slogan |
| macOS blocked the change | macOS said no | Jokey |
| Still turning sleep back on | Hang on | Filler |
| Stim+ didn't answer | XPC connection timed out | Internals |
| Hide desktop items | Desktop | Doesn't say what turning it on does |

`scripts/voice.py` catches the obvious ones. Add a phrase to it when one slips through. Changing copy people already see? Show the old and new lines first.

## Commits

One short sentence saying what changed. One change per pull request.

## Reviewing pull requests

Maintainers only. Every review ends with a drafted reply to the contributor, in the maintainer's voice and two short sentences at most: thanks, then what was merged or left out. Show the exact words first. Nothing is posted, approved, merged or closed until the maintainer says yes to it.

## Changelog

When users would notice a change, add one bullet under **Unreleased** in `CHANGELOG.md`. It becomes the release notes. Every release bumps the middle number (1.1.0, then 1.2.0), never the last. So:

- Start with **Added**, **Improved**, **Changed**, **Fixed** or **Removed**
- One short line, for users, no full stop, in the voice under **Copy**: `- Added theme & toggle color settings`
- Skip refactors, docs and tests. Merge bullets about the same thing

## Keeping the README in sync

The README is a landing page made of SVG pictures, drawn from the app's own sizes, colors, fonts and icons. Adding, renaming or removing a card isn't done until the README and changelog say so too.

- Name every card and reading in the feature picture's alt text. `scripts/check.sh` fails if one is missing
- Changed how a card looks or reads? Run `assets/readme/make.sh` and look at what changed in `assets/readme/pictures/`. Tokens and icons follow the app; cards' words, and the layout of a view you changed, are copied in `assets/readme/render.swift`
- The page's words and layout are in there too. Phones get their own layout, so check both, in light and dark
- GitHub allows no fonts, scripts or outside files in an SVG. Text is drawn as outlines and motion is CSS, only on two tiles, and still for people who prefer less
- Every core feature gets a tile, in the same release. Small ones share one, or stay in the changelog

## Releasing

Maintainers only: `scripts/release.sh` ships what's under Unreleased; `--dry-run` shows it first. Setup is at the top of the script. Installed copies update themselves once nothing is running, unless the user turned automatic updates off. `Updater` depends on the `Console.zip` name and the `v` tag prefix.

Changed `Updater`, or how Console quits? Before releasing, install a build signed with the release certificate and a version below the live one, and watch it update itself. A broken updater can't fix itself: everyone on it has to download Console again.

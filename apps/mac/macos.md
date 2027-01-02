# macOS notes

Behavior we learned the hard way. Read the part you're changing, and add what you find. Measured on macOS 27.3 unless noted.

## Panel

- **Keep `MenuBarExtra`.** From macOS 27 the system only highlights a menu bar icon for its own menu, popover or `MenuBarExtra` window
- **The corner is 16.** The system draws the shadow and rim from its own shape, so any other radius shows
- **Never give `Root` a flexible height.** The window would grow but not shrink
- **Close with `dismiss()`.** `NSWindow.close()` leaves the icon highlighted
- **Open it from code with `MenuBarItem`.** `MenuBarExtra` can't be opened, and from macOS 27 clicking its button from code does nothing. The private `_requestExpandedInterfaceSession` does what a real click does, highlight and keyboard included
- **Don't use the system scroll edge effect** under the header. It draws a visible band
- **Switches ignore masks.** Native controls draw in their own layer, so fade them with `.edgeFade()`
- **Use `CardGrid`, not `LazyVGrid`,** which builds cards late, so they fly in
- **Rolling text costs the same unseen.** macOS draws every frame of `.numericText()` on the main thread, for about a second whatever the animation, and keeps each letter size it drew in memory. `.stillOutOfSight()` ends it where nobody looks. Measured on 27.4
- **Tell a page's views something with an object,** like `PageState`. When an environment value changes, SwiftUI checks every view on the page, which can take longer than a frame
- **macOS 26 is the minimum.** Going lower broke the window's corners and size

## Permissions

- **Pick files instead of asking for Full Disk Access.** An Open dialog on the exact file needs one click and no restart, and also covers commands Console runs, such as `defaults`
- **Full Disk Access is hard to give.** Since 27.3 it takes about eight clicks, a password and a restart, with no link to the list
- **System Settings can't be read** without Accessibility, which shows the very indicator we hide. So `SystemSettings` holds measured positions, and returns nil when unsure. Measure again after a macOS update
- **A permission belongs to who signed the app.** Signed with another certificate, macOS asks again, so `build.sh` signs like a release when it can
- **Moving the app breaks its helper and login item.** macOS remembers the old path. `Registration.follow` registers again
- **So does signing it differently.** macOS won't start a helper signed by anyone but who registered it, and says so only in launchd's log: `EX_CONFIG`. `Registration` goes by the exact build, not the version
- **Register one thing at a time.** Registering the helper while the login item is off fails, as macOS sees the whole app as off

## Camera

- **A signed app needs the camera entitlement.** With the hardened runtime and without it, macOS says no and never asks
- **Cameras come and go.** `CameraFeed` follows `systemPreferredCamera`, as Apple asks, and starts on its own queue since starting blocks
- **It takes about 0.7 seconds to a first picture,** half that within seconds of the last time, and a smaller picture is no faster. `startRunning` returns long before, so `FirstPicture` waits for a frame. The first `AVCaptureDeviceInput` adds a tenth, which `prepare` spends when the panel opens. It doesn't turn the camera on
- **Brightness has no public API on Apple silicon.** `Brightness` uses `DisplayServices`, a private framework, and does nothing if it's gone
- **Only the app in front sets the cursor**, and a menu bar panel's app never is, so `NSCursor.set()` does nothing. `Cursor` turns on the private `SetsCursorInBackground`. Even then `pointerStyle` and cursor rects fall back to the arrow on a redraw. A tracking area that sets the cursor on enter, move and `cursorUpdate` holds
- **The preferred camera starts out as nil.** The first time an app reads `systemPreferredCamera`, macOS hasn't looked yet and says there's none. `default(for: .video)` already knows, so `CameraFeed` falls back to it
- **Never reuse a capture session.** One that already ran, or that gets its preview while starting, fails with `-67397`. `Video` makes a new one each time and connects the preview first
- **SwiftUI can't clip or scale live video** reliably, so `StageView` moves its layers itself, every frame
- **The mirror leaves the keyboard with the panel.** A menu bar panel closes when it loses it, and there'd be no card to go back to

## Stim

- **Stim** holds IOKit assertions. **Stim+** adds `pmset disablesleep`, through a root helper
- **The helper holds a six-second lease,** renewed every two. It turns sleep back on when the lease ends, on disconnect, at shutdown and when it's replaced. A journal covers a crash
- **Both sides check the other's signature:** same team, exact identifier. Only on or off crosses between them
- **macOS only looks at the lid as it moves.** With sleep back on under a closed lid, the Mac stays awake, screen too. `Lid` puts it to sleep, unless macOS says a closed lid shouldn't, as with an external display
- **Off means confirmed.** If the helper can't be reached, the power manager's `SleepDisabled` flag decides

## Protection Override

- **There are two indicators:** a Live Activity, and a menu bar icon macOS falls back to when that's hidden
- **Write Control Center's list with CFPreferences.** A `defaults` write by path goes unnoticed until MenuBarAgent restarts
- **Set the icon's visibility twice,** with and without `-currentHost`
- **Each new icon ignores the setting** until it changes, so Console allows it, then disallows it. macOS makes a new one when an app starts using the permission again, and when MenuBarAgent restarts
- **The icon has no window to look for.** `IconWatcher` follows the one log line that announces it. This needs an admin account

## Apps in the background

- **A quit app can still be in the Dock,** from macOS 27 on, as "Running in Background". That's anything it started that hasn't ended, or a helper app without a Dock icon
- **`lsappinfo` knows which.** `find --includeExitedApplications` lists them, and `info` has the numbers of what's left. No permission needed. Asked about an app that's gone, `info` can answer about another
- **Its children aren't all its own.** macOS counts every app opened from it, such as one opened from Terminal, so `lsappinfo kill -childapps` would close those too. Console ends only what's inside the app or was started by it, and asks, where the Dock forces

## Peek

- **A page in Peek is a stranger,** even from this Mac. It gets nothing from Console: no camera or microphone, clicks, typing, dialogs, new windows, downloads or other apps, and nothing it saves is kept. It can still load from the internet, as in a browser
- **It stays on its own port.** A redirect anywhere else is turned down

## Menu bar

- **Hide it the way System Settings does,** in three steps: save `_HIHideMenuBar`, call the window server, post `AppleInterfaceMenuBarHidingChangedNotification`. The desktop's menu bar follows the preference, so the window server alone changes nothing you can see. No permission needed
- **It stays out while a menu bar panel is open,** so Console closes its own after hiding it
- **App menus can hide on their own** with `MenuBarShowMenuItemsOnHover`, seen in 27.3. It works from the global domain, which needs no permission. The menu bar's own `com.apple.MenuBar` group has it too, but that folder is protected. They show while a panel is open
- **Full screen is a separate setting,** `AppleMenuBarVisibleInFullscreen`. Console leaves it alone

## Dock

- **Ask the Dock, not `defaults`.** `CoreDockSetAutoHideEnabled` is what System Settings calls. It moves right away, where `defaults` needs the Dock restarted. No permission needed

## Storage

- **List what's safe, never what isn't.** Apps keep models, browsers and whole environments in `~/Library/Caches`. A cache counts only when it's named after an installed app that isn't running
- **A build folder needs proof:** the tool's own mark, what it's rebuilt from, ignored by git, and nothing in it committed. A name like `build` or `dist` proves nothing
- **When unsure, skip:** links, anything changed in the last ten minutes, projects without git, output in use
- **Check again right before deleting**
- **Never trust a project's git settings.** They can name commands for git to run, and a clone can carry them as plain files. Ask only through `Project.ask`

## AI usage

- **Ask the service's own tool, never its website.** It signs in and goes online by itself, so Console holds no key and makes no request. Asking uses none of the plan
- **Claude Code** answers `get_usage` over `--input-format stream-json`. Seen in 2.1.358, and not documented. `--safe-mode` keeps the user's plugins, hooks and servers from starting too. Starting it keeps a core busy for about 5 seconds, so it's never asked while the panel is closed
- **Codex** answers `account/rateLimits/read` from `codex app-server`. Seen in 0.180. `primary` isn't always the short limit: some plans only have a weekly one, so go by `windowDurationMins`. Signed out is error -32600, offline is -32603
- **Apps don't get the Terminal's `PATH`.** `Service` looks where the installers put these tools, and in the ChatGPT app, which comes with Codex

## Other

- **Apple ships an app called Console.** Match ours by bundle ID or path, never by name
- **To check a layout without clicking,** render it with `ImageRenderer` in a scratch script. It can't draw native switches

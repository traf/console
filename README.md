<div align="center">

<p><picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/logo-dark.svg">
  <img src="docs/logo-light.svg" width="72" height="72" alt="">
</picture></p>

<h3>Console — A native utility app for Mac</h3>

<p><picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/requires-dark.svg">
  <img src="docs/requires-light.svg" height="28" alt="Requires M1 or later and macOS 26+">
</picture></p>

<p><a href="https://github.com/traf/console/releases/latest/download/Console.zip"><picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/download-dark.svg">
  <img src="docs/download-light.svg" height="40" alt="Download for macOS">
</picture></a><br><br></p>

<p><img src="docs/console.png" width="100%" alt="Console open from the menu bar, with switches to keep your Mac awake and hide what's on screen"></p>

</div>

### What it does

- **Keeps your Mac awake**, even with the lid closed
- **Hides desktop icons and widgets**, and the Protection Override indicator
- **Shows memory and CPU**, and quits the apps using the most
- **Frees up space** by clearing caches, build files and simulators

Everything you switch on can be switched back. Nothing leaves your Mac, and updates install themselves.

### Build it yourself

```bash
git clone https://github.com/traf/console.git
cd console && scripts/build.sh
```

Needs Xcode 26. Stim+ also needs an Apple Development certificate. See [how to contribute](.github/CONTRIBUTING.md).

<sub>[MIT](LICENSE) © [VisualSystem™](https://visual.systems). The logo and icons are for use in Console only. Type is [Geist](Resources/Fonts/OFL.txt).</sub>

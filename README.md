<div align="center">

<p><picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/logo-dark.svg">
  <img src="docs/logo-light.svg" width="72" height="72" alt="">
</picture></p>

<h3>Console — A native menu bar utility for Mac</h3>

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

<table>
<tbody>
<tr>
<td width="300" valign="top" nowrap><br><img src="docs/icons/stim.svg" width="24" height="24" alt=""><br><br><b>Stim</b><br>Keep your display awake<br><br></td>
<td width="300" valign="top" nowrap><br><img src="docs/icons/stim-plus.svg" width="24" height="24" alt=""><br><br><b>Stim+</b><br>Awake with lid closed<br><br></td>
<td width="300" valign="top" nowrap><br><img src="docs/icons/hide-dock.svg" width="24" height="24" alt=""><br><br><b>Hide Dock</b><br>Hover edge to show<br><br></td>
<td width="300" valign="top" nowrap><br><img src="docs/icons/hide-menu-bar.svg" width="24" height="24" alt=""><br><br><b>Hide menu bar</b><br>Move cursor up to show<br><br></td>
</tr>
</tbody>
<tbody>
<tr>
<td width="300" valign="top" nowrap><br><img src="docs/icons/hide-desktop-items.svg" width="24" height="24" alt=""><br><br><b>Hide desktop items</b><br>Icons and widgets<br><br></td>
<td width="300" valign="top" nowrap><br><img src="docs/icons/hide-override-icon.svg" width="24" height="24" alt=""><br><br><b>Hide override icon</b><br>For Protection Override<br><br></td>
<td width="300" valign="top" nowrap><br><img src="docs/icons/memory.svg" width="24" height="24" alt=""><br><br><b>Memory</b><br>Quit the biggest apps<br><br></td>
<td width="300" valign="top" nowrap><br><img src="docs/icons/cpu.svg" width="24" height="24" alt=""><br><br><b>CPU</b><br>See how busy it is<br><br></td>
</tr>
</tbody>
<tbody>
<tr>
<td width="300" valign="top" nowrap><br><img src="docs/icons/disk.svg" width="24" height="24" alt=""><br><br><b>Disk</b><br>See your free space<br><br></td>
<td width="300" valign="top" nowrap><br><img src="docs/icons/junk.svg" width="24" height="24" alt=""><br><br><b>Junk</b><br>Clear caches and builds<br><br></td>
</tr>
</tbody>
</table>

Free and open source. Nothing leaves your Mac.

### Build it yourself

```bash
git clone https://github.com/traf/console.git
cd console && scripts/build.sh
```

Needs Xcode 26. Stim+ also needs an Apple Development certificate. See [how to contribute](.github/CONTRIBUTING.md).

<sub>[MIT](LICENSE) © [VisualSystem™](https://visual.systems). The logo and icons are for use in Console only. Type is [Geist](Resources/Fonts/OFL.txt).</sub>

# EveEm 0.4.0

- Renamed the project from Kestrel to EveEm (the GitHub repository is still called kestrel-linux until it is renamed in GitHub settings).
- New logo: a crescent moon circled by a thin gold orbit, with an evening star.
- Wallpapers: Eclipse (default), Aurora and Orbit as SVG, plus Dawn, Day, Dusk and Night.
- The system now identifies itself as EveEm (os-release, issue, lsb-release, release marker). It is still declared as Debian-based (ID_LIKE=debian).
- The login screen uses the Eclipse wallpaper and the EveEm logo.
- Build checks now require the EveEm identity and all seven wallpapers inside the image.

- New first-login look (applied once per user): top bar with the logo, a centered clock, spaced status icons and a quick settings button; dark panel color; gold-lined dock (Plank) with Files, Chromium, VSCodium, Terminal and Settings pinned.
- Windows-key search launcher (Rofi) that lists every app and shows a scrollbar; Super+R refreshes the desktop; Super+A opens quick settings (volume, brightness, memory, battery).
- White DMZ cursor, tap-to-click on touchpads, dark terminal colors.
- Chromium is the default browser (Firefox removed). VSCodium is installed from its official package source during the build; if that source is unreachable the image is built without it and the log says so.

- Boot screen (Plymouth): night gradient with the pulsing logo. If it misbehaves, press Esc during boot to see the text, or edit the boot entry in GRUB (press e) and remove `quiet splash`.

Not yet done: the GRUB boot-menu look and the right-click menu with Refresh. None of this has been built or booted yet: the package names, the Plank dock theme, the first-login setup and the VSCodium step are all unverified until the first cloud build and a boot test.

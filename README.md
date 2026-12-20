# lidless

[![CI](https://github.com/np25071984/lidless/actions/workflows/ci.yml/badge.svg)](https://github.com/np25071984/lidless/actions/workflows/ci.yml)

Keeps the built-in MacBook display dark whenever an external monitor is connected, with the pointer and every window on the monitor, and restores its previous brightness when you unplug — clamshell-mode behaviour without closing the lid.

A single small binary run as a launchd service: no app, no Dock icon, no menu bar, and no privacy permission to grant. You control it with `lidless start | stop | status | …`.

## What macOS gets wrong

**Nothing turns the built-in screen off for you.** macOS has no option to switch off the built-in display when an external monitor is connected. The only automatic way is to close the lid.

**Turning it off by hand is a chore.** It takes several presses of the brightness key, or a drag of the brightness slider all the way down: a routine nobody asked for, every time you dock.

**It doesn't last.** Whenever the Mac, or just its displays, wake from sleep, or you plug in the charger, macOS lights the built-in screen again, and you do it all over.

**A dark screen is still a screen.** With its brightness at zero, the built-in panel is still part of the desktop: the pointer and windows wander onto it, and if it is the main display it keeps the menu bar, the Dock and every window, leaving the monitor an empty desktop.

## Install

Needs macOS 13 or later, on Apple Silicon or Intel. In Terminal:

```bash
curl -fsSL https://raw.githubusercontent.com/np25071984/lidless/main/install.sh | sh
```

This downloads the latest release, checks its checksum, installs `~/.local/bin/lidless` and starts the service. From then on it starts at every login, and launchd restarts it if it crashes.

**Upgrade** by running the same command again. **Remove** it with `lidless uninstall`: it stops the service, relights the panel, and removes the binary, its launchd file, its log and the saved brightness.

To install a particular release, or somewhere other than `~/.local`, set `LIDLESS_VERSION=v0.2.0` or `LIDLESS_PREFIX=/opt/lidless` for `sh`, after the `|`.

Releases from 0.2.1 on carry a build provenance attestation, which proves the tarball was built by this repository's release workflow. Check a downloaded one with `gh attestation verify lidless-macos.tar.gz --repo np25071984/lidless`.

### With Homebrew

```bash
brew trust --tap https://github.com/np25071984/lidless
brew tap np25071984/lidless https://github.com/np25071984/lidless
brew install lidless
brew services start lidless
```

The two-argument `brew tap` points at this repository directly, so the formula lives alongside the source instead of in a separate `homebrew-*` tap.

The `brew trust` step is not optional. Current Homebrew refuses to load formulae from third-party taps until they are trusted, and the failure is reported as `Error: Cannot tap ...: invalid syntax in tap!`, which is misleading — there is nothing wrong with the formula. Trust is matched against the tap's **remote URL**, so the URL form above is what matches.

Upgrade with `brew upgrade lidless && brew services restart lidless`: Homebrew does not restart a running service on upgrade. Remove with `brew services stop lidless && brew uninstall lidless && rm -f ~/.local/state/lidless-brightness`.

Use either Homebrew or the installer, not both: two copies would fight over the backlight. To switch from the installer, run `lidless uninstall` first.

### Building from source

Needs the Xcode command line tools.

```bash
./build.sh                                   # build build/lidless
./build.sh --install                         # also install ~/.local/bin/lidless and restart the service
./build.sh --install --prefix /opt/lidless   # /opt/lidless/bin/lidless
./build.sh --universal                       # Apple Silicon and Intel in one binary, as releases are
swift test                                   # the decision logic
```

## Commands

| Command | |
|---|---|
| `lidless start` | start the service, writing its launchd file if it is missing or points at another binary |
| `lidless stop` | stop it, relight the panel and undo its mirroring; it starts again at the next login |
| `lidless restart` | restart it |
| `lidless status` | launchd state, pid, log, docking state, the brightness to restore, and every online display. Exits 0 when running, 3 when not. |
| `lidless logs` | follow the service's log |
| `lidless once` | apply the right state now, without the service |
| `lidless off` | switch the built-in display off |
| `lidless on` | switch it back on, at the remembered brightness |
| `lidless run` | the service in the foreground; what launchd runs |
| `lidless uninstall` | stop the service and remove lidless |
| `lidless version` | |

`launchctl` sees the service like any other agent:

```bash
launchctl print gui/$UID/io.github.np25071984.lidless
launchctl kickstart -k gui/$UID/io.github.np25071984.lidless
```

Installed with Homebrew, the service belongs to `brew services` (label `sh.brew.lidless`). `lidless start`, `stop` and `restart` then hand over to `brew services`, so the two never disagree.

The log is `~/Library/Logs/lidless.log`, or `$(brew --prefix)/var/log/lidless.log` under `brew services`; `lidless status` shows which. The brightness to restore on undock is remembered in `~/.local/state/lidless-brightness`.

## How it works

Brightness is driven through `DisplayServicesSetBrightness` from the private `DisplayServices` framework, resolved at runtime with `dlsym` — on Apple Silicon that is the only way to control the built-in panel's backlight. Setting it to `0.0` switches the backlight off; that is the same value macOS itself parks the panel at when the lid is shut.

Two details that are easy to get wrong:

- **The built-in panel is found via `CGGetOnlineDisplayList`, not `CGGetActiveDisplayList`.** With the lid shut or while mirroring, it drops out of the active list while still being the display whose backlight matters.
- **Docking state is polled every 2 seconds rather than driven by `CGDisplayRegisterReconfigurationCallback`.** That callback is not delivered to a background launchd agent, which fails silently — the process stays alive with an empty error log and simply never reacts. The callback is still registered as a fast path when it does fire.

Brightness is only written when the docking state *changes*, and while docked on wake (of the Mac, or of the displays alone), on opening the lid (seen as the panel being mirrored again), when the power source changes and shortly after login, because macOS relights the panel itself then. Otherwise brightness is left to you and to macOS's own rules, such as dimming on battery. On those a lit panel is switched off again, whoever lit it; to keep the built-in panel on while docked, `lidless stop`. The level restored on undock stays the one noted on docking, not the one macOS relit the panel at. An external display that reports asleep while macOS has put the displays to sleep still counts as plugged in. One that reports asleep otherwise has been switched off into standby, and counts as unplugged, like one that goes offline when switched off. macOS's display sleep and wake notifications arrive only to a process running a full app event loop, so the service runs one, with no Dock icon or menu. On its first check while undocked, the service keeps the current brightness, and restores the saved one only if the panel was left dark. When the service stops while docked, it relights the panel first, except at logout (and so at restart and shut down): lighting the panel while macOS switches to the login window can freeze the Mac. From logout on, the panel is left as it is, dark at the login window, until the next session's first check. While docked, the service also mirrors the built-in panel to an external display, so the panel is no screen of its own: the pointer cannot reach it and no window can sit on it. It mirrors to the main display if that is external, so nothing moves; otherwise to the largest external display, which becomes main and gets the menu bar, the Dock and every window. The external display keeps its own resolution; macOS scales the dark panel's picture to match. A mirror you set up yourself, either way round, is left as it is. With the lid shut, the panel is no screen already, and is left as it is too. The mirror is made with `CGCompleteDisplayConfiguration(…, .forAppOnly)`, so macOS undoes it as soon as the service exits, however it exits, even if it crashes: stopping, uninstalling or logging out always puts back the arrangement you had. Unplugging undoes it too, and the service mirrors again when you plug in. Every change of arrangement moves windows, so the mirror follows only the displays, never the panel's brightness, which macOS relights over and over: a monitor switched off into standby, which stays online, relights the panel still mirrored, showing your whole desktop scaled, and nothing moves. A mirror macOS refuses is tried five times, then again after wake, docking again or another monitor, so a display that will not mirror is not reconfigured every 2 seconds. Monitors that mirror one another are left as they are: the panel joins the one they mirror. `lidless once` does not mirror, since macOS would undo it as the command exits. The rules are specified by `Tests/lidlessTests/PolicyTests.swift`.

The binary carries an ad-hoc signature only. lidless asks for no privacy permission, so nothing is tied to its signature or path, and an upgrade or a move needs nothing granted again.

## Cost

Measured on this machine, one poll every 2 seconds (43,200 per day):

| Operation | Per call | Per day |
|---|---|---|
| Topology scan (every tick) | 50 µs | 2.2 s |
| Brightness read (undocked only) | 50 µs | 2.1 s |
| State write, value unchanged | 1 ns | ~0 |
| State write, value changed | 431 µs | only on real change |

Roughly 2–4 seconds of CPU per day, about 0.003% of one core. Over a 10-second sample: no measurable CPU time, zero idle wakeups, a flat 3.4 MB of private memory, power score 0.0. The poll timer carries a 1-second tolerance so macOS can coalesce its wakeup with other timers.

The state write is guarded by a cached comparison. Without that guard it would rewrite the same value on every tick while undocked: 43,200 disk writes a day, and most of the tool's cost.

## FAQ

**Does it disable the display, or just darken it?** It darkens it and mirrors it to the external display. Disabling would add little: the backlight is already off, and while mirrored macOS sees one screen, so the pointer and windows stay on the monitor. It would also need private SkyLight calls that can leave the Mac with no usable display if something goes wrong mid-change, after an unplug, sleep or crash. Mirroring fails safe: at worst, both screens show the same picture.

**Can I use the built-in panel as a second screen while docked?** Not with lidless running: it mirrors the panel again if you separate it. Run `lidless stop` for that, and `lidless start` to go back.

## Known limitation

An iPad used with Sidecar, or a screen you AirPlay to, counts as an external monitor: the panel goes dark, and if the built-in panel is the main display, it is mirrored to the iPad or screen, which then gets the menu bar, the Dock and every window. Run `lidless stop` while you use one.

Setups with several external monitors have not yet been checked on a real desk. The panel should mirror the main external display, or the largest one if the built-in panel is main, with the others staying separate screens. Please open an issue if it does something else.

## Changelog

### 0.4.0 — 2026-12-20

While docked, mirror the dark built-in panel to the external display, so the pointer and windows can no longer wander onto it. Where the built-in panel was the main display, as on a fresh install, the menu bar, the Dock and every window stayed on it, dark, while the monitor showed an empty desktop; they now move to the monitor. A mirror you set up yourself is left as it is, and stopping the service puts back the arrangement you had.

Upgrading: run the installer again, or with Homebrew: `brew upgrade lidless && brew services restart lidless`. To keep using the panel as a second screen while docked, run `lidless stop`.

### 0.3.0 — 2026-11-18

Darken the panel again when the displays wake from idle sleep, not only when the Mac wakes: macOS relit it, so after the displays slept the panel stayed on. Darken it again also when the power source changes: plugging in the charger relit a dark panel. Sleeping displays no longer count as unplugged, which relit the panel each time they went to sleep. Darkening again no longer replaces the level restored on undock with the one macOS relit the panel at.

Upgrading: run the installer again, or with Homebrew: `brew upgrade lidless && brew services restart lidless`.

### 0.2.1 — 2026-11-12

Darken the panel again shortly after login while docked: macOS relit it as the session finished loading, so after a restart with a display plugged in the panel stayed on.

Upgrading: run the installer again, or with Homebrew: `brew upgrade lidless && brew services restart lidless`.

### 0.2.0 — 2026-11-01

Installed from a prebuilt release instead of built from source, and controlled with `lidless <command>` instead of flags. Stopping the service while docked relights the panel.

Upgrading from 0.1.x with `install.sh`: `launchctl bootout gui/$UID/com.local.lidless; rm ~/Library/LaunchAgents/com.local.lidless.plist ~/.local/bin/lidless`, then run the installer. With Homebrew: `brew upgrade lidless && brew services restart lidless`.

### 0.1.1

Re-darken the panel on wake while docked, and keep the current brightness on first start.

### 0.1.0

First release.

## License

MIT — see [LICENSE](LICENSE).

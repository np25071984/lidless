# lidless

[![CI](https://github.com/np25071984/lidless/actions/workflows/ci.yml/badge.svg)](https://github.com/np25071984/lidless/actions/workflows/ci.yml)

Keeps the built-in MacBook display dark whenever an external monitor is connected, with the pointer and every window on the monitor, and restores its previous brightness when you unplug — clamshell-mode behaviour without closing the lid.

A single small binary run as a launchd service: no app, no Dock icon, no menu bar, and no privacy permission to grant. You control it with `lidless start | stop | status | …`.

## What macOS gets wrong

**Nothing turns the built-in screen off for you.** macOS has no option to switch off the built-in display when an external monitor is connected. The only automatic way is to close the lid.

**Turning it off by hand is a chore.** It takes several presses of the brightness key, or a drag of the brightness slider all the way down: a routine nobody asked for, every time you dock.

**It doesn't last.** Whenever the Mac, or just its displays, wake from sleep, or you plug in the charger, macOS lights the built-in screen again, and you do it all over.

**A dark screen is still a screen.** With its brightness at zero, the built-in panel is still part of the desktop: the pointer and windows wander onto it, and if it is the main display it keeps the menu bar, the Dock and every window, leaving the monitor an empty desktop.

## What it does

- Darkens the built-in panel when you connect a monitor, keeps it dark when macOS relights it (on wake, on opening the lid, on plugging in the charger, after login), and restores your brightness when you unplug.
- Mirrors the dark panel to the monitor, so the pointer, the menu bar, the Dock and every window stay on the monitor.
- Leaves your own arrangement alone: a mirror you set up yourself is kept, and stopping lidless puts back the arrangement you had.

## What it doesn't do

- It doesn't disable the panel. It switches its backlight off and mirrors it, which already keeps everything on the monitor. Disabling would add little, and needs private SkyLight calls that can leave the Mac with no usable display if something goes wrong mid-change; mirroring at worst shows the same picture twice.
- It doesn't let you use the panel as a second screen while docked: it mirrors it again. Run `lidless stop` for that, and `lidless start` to go back.
- It doesn't tell an iPad used with Sidecar, or a screen you AirPlay to, from a monitor: the panel goes dark, and if it is the main display, it is mirrored to the iPad or screen, which then gets the menu bar, the Dock and every window. Run `lidless stop` while you use one.
- It hasn't been checked with several external monitors. The panel should mirror the main external display, or the largest one if the built-in panel is main, with the others staying separate screens. Please open an issue if it does something else.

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

```mermaid
stateDiagram-v2
    direction LR
    [*] --> Undocked
    Undocked --> Docked: monitor connected
    Docked --> Undocked: monitor unplugged or switched off
    Docked --> Docked: wake, lid opened, charger, login
    Undocked: Undocked<br/>panel lit at your brightness
    Docked: Docked<br/>panel dark and mirrored
```

On connecting, lidless notes the panel's brightness, darkens it and mirrors it. While docked, it darkens it again whenever macOS relights it. On unplugging, it relights the panel at the noted brightness. The rules are specified by `Tests/lidlessTests/PolicyTests.swift`.

### Darkening

- Brightness is set with `DisplayServicesSetBrightness` from the private `DisplayServices` framework, resolved at runtime with `dlsym`: on Apple Silicon it is the only way to control the built-in panel's backlight.
- `0.0` switches the backlight off: the value macOS itself parks the panel at when the lid is shut.
- The built-in panel is found with `CGGetOnlineDisplayList`, not `CGGetActiveDisplayList`: with the lid shut or while mirroring, it drops out of the active list but is still the display whose backlight matters.

### Noticing a monitor

- Displays are checked every 2 seconds. `CGDisplayRegisterReconfigurationCallback` is not reliably delivered to a background launchd agent, which then fails silently, so it is only a fast path.
- A monitor that reports asleep while macOS has put the displays to sleep still counts as connected. One that reports asleep otherwise has been switched off into standby, and counts as unplugged, like one that goes offline when switched off.
- macOS's display sleep and wake notifications arrive only to a process running a full app event loop, so the service runs one, with no Dock icon or menu.

### When brightness changes

- Only when you connect or unplug a monitor, and, while docked, when macOS relights the panel: on wake (of the Mac, or of the displays alone), on opening the lid, on a change of power source and shortly after login.
- Otherwise brightness is left to you and to macOS's own rules, such as dimming on battery. To keep the panel lit while docked, run `lidless stop`.
- The level restored on unplugging is the one noted on connecting, not one macOS relit the panel at.
- On its first check while undocked, the service keeps the current brightness, and restores the saved one only if the panel was left dark.

### Mirroring

- While docked, the panel is mirrored to a monitor, so it is no screen of its own: the pointer cannot reach it and no window can sit on it.
- The target is the main display if that is a monitor, so nothing moves; otherwise the largest monitor, which becomes main and gets the menu bar, the Dock and every window. A monitor that itself mirrors another is never the target.
- The monitor keeps its own resolution; macOS scales the dark panel's picture to match.
- A mirror you set up yourself, either way round, is left as it is, and so is a panel with its lid shut.
- The mirror is made with `CGCompleteDisplayConfiguration(…, .forAppOnly)`, so macOS undoes it as soon as the service exits, however it exits, even if it crashes. Unplugging undoes it too; the service mirrors again when you plug in.
- Every change of arrangement moves windows, so the mirror follows only the displays, never the panel's brightness, which macOS relights over and over. A monitor switched off into standby, which stays online, relights the panel still mirrored: it shows your whole desktop, scaled, and nothing moves.
- A mirror macOS refuses is tried five times, then again after wake, on connecting again or with another monitor, so a display that will not mirror is not reconfigured every 2 seconds.
- `lidless once` does not mirror: macOS would undo it as the command exits.

### Stopping and logging out

- Stopping while docked relights the panel, and macOS puts back the arrangement you had.
- From logout on (and so at restart and shut down), the panel is left as it is, dark at the login window, until the next session's first check: lighting it while macOS switches to the login window can freeze the Mac.

### Signing

The binary carries an ad-hoc signature only. lidless asks for no privacy permission, so nothing is tied to its signature or path, and an upgrade or a move needs nothing granted again.

## Performance impact

Measured on this machine, one poll every 2 seconds (43,200 per day):

| Operation | Per call | Per day |
|---|---|---|
| Topology scan (every tick) | 50 µs | 2.2 s |
| Brightness read (undocked only) | 50 µs | 2.1 s |
| State write, value unchanged | 1 ns | ~0 |
| State write, value changed | 431 µs | only on real change |

Roughly 2–4 seconds of CPU per day, about 0.003% of one core. Over a 10-second sample: no measurable CPU time, zero idle wakeups, a flat 3.4 MB of private memory, power score 0.0. The poll timer carries a 1-second tolerance so macOS can coalesce its wakeup with other timers.

The state write is guarded by a cached comparison. Without that guard it would rewrite the same value on every tick while undocked: 43,200 disk writes a day, and most of the tool's cost.

## Changelog

What changed in each release is in [CHANGELOG.md](CHANGELOG.md).

## License

MIT — see [LICENSE](LICENSE).

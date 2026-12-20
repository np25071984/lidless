# Changelog

What changed in each release, and what an upgrading user has to do.

## 0.4.0 — 2026-12-20

While docked, mirror the dark built-in panel to the external display, so the pointer and windows can no longer wander onto it. Where the built-in panel was the main display, as on a fresh install, the menu bar, the Dock and every window stayed on it, dark, while the monitor showed an empty desktop; they now move to the monitor. A mirror you set up yourself is left as it is, and stopping the service puts back the arrangement you had.

Upgrading: run the installer again, or with Homebrew: `brew upgrade lidless && brew services restart lidless`. To keep using the panel as a second screen while docked, run `lidless stop`.

## 0.3.0 — 2026-11-18

Darken the panel again when the displays wake from idle sleep, not only when the Mac wakes: macOS relit it, so after the displays slept the panel stayed on. Darken it again also when the power source changes: plugging in the charger relit a dark panel. Sleeping displays no longer count as unplugged, which relit the panel each time they went to sleep. Darkening again no longer replaces the level restored on undock with the one macOS relit the panel at.

Upgrading: run the installer again, or with Homebrew: `brew upgrade lidless && brew services restart lidless`.

## 0.2.1 — 2026-11-12

Darken the panel again shortly after login while docked: macOS relit it as the session finished loading, so after a restart with a display plugged in the panel stayed on.

Upgrading: run the installer again, or with Homebrew: `brew upgrade lidless && brew services restart lidless`.

## 0.2.0 — 2026-11-01

Installed from a prebuilt release instead of built from source, and controlled with `lidless <command>` instead of flags. Stopping the service while docked relights the panel.

Upgrading from 0.1.x with `install.sh`: `launchctl bootout gui/$UID/com.local.lidless; rm ~/Library/LaunchAgents/com.local.lidless.plist ~/.local/bin/lidless`, then run the installer. With Homebrew: `brew upgrade lidless && brew services restart lidless`.

## 0.1.1

Re-darken the panel on wake while docked, and keep the current brightness on first start.

## 0.1.0

First release.
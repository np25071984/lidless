// What to do with the built-in panel on each check, given whether an external
// display is connected now and what was seen last time. Pure, so it is tested
// without displays: Tests/lidlessTests/PolicyTests.swift.

struct Policy {
    /// At or below this level the panel counts as dark. 0 is off; the margin
    /// covers DisplayServices reporting a not-quite-zero level.
    static let darkLevel: Float = 0.05

    enum Action: Equatable {
        case nothing
        /// Note the current level, then switch the backlight off.
        case darken
        /// Restore the remembered level.
        case light
        /// Remember this level for the next undock; the panel is not touched.
        case remember(Float)
        /// Switch the backlight off again, keeping the level noted on docking:
        /// the one now is macOS's, not the user's.
        case darkenAgain
    }

    /// Whether an external display was connected at the last check; nil
    /// before the first.
    private(set) var docked: Bool?

    /// From logout until it is cancelled. Lighting the panel while macOS
    /// switches to the login window can freeze the Mac, so the panel is left
    /// as it is; the next session's first check sets it again.
    var loggingOut = false

    /// Whether stopping relights the panel: only one this service darkened,
    /// since nothing would relight it on undock; one dimmed by hand stays as
    /// it is. Not at logout.
    var relightsOnStop: Bool { docked == true && !loggingOut }

    static func isLit(_ brightness: Float?) -> Bool {
        brightness.map { $0 > darkLevel } ?? false
    }

    /// Whether an external display is connected, from each online display:
    /// whether it is the built-in one and whether it is asleep. On display
    /// sleep an external display stays online and reports asleep, which is
    /// not unplugging. Some monitors switched off at their power button also
    /// stay online and report asleep, which is: the difference is that only
    /// display sleep comes with macOS's notification, `screensAsleep`.
    static func docking(_ displays: [(builtin: Bool, asleep: Bool)], screensAsleep: Bool) -> Bool {
        displays.contains { !$0.builtin && (!$0.asleep || screensAsleep) }
    }

    /// Acts only on a *change* in docking state, so brightness is left to
    /// macOS and the user otherwise. `reassert` darkens a lit panel again
    /// while docked, after wake, a power source change and login, when macOS
    /// relights it itself. To keep the panel lit while docked, stop the service.
    mutating func next(docked now: Bool, brightness: Float?, reassert: Bool = false) -> Action {
        if loggingOut { return .nothing }
        defer { docked = now }
        let lit = Policy.isLit(brightness)

        // First check while undocked: keep the user's brightness, unless an
        // earlier run left the panel dark.
        if docked == nil && !now {
            return lit ? .remember(brightness!) : .light
        }
        if docked != now {
            return now ? .darken : .light
        }
        if now {
            return reassert && lit ? .darkenAgain : .nothing
        }
        // Undocked and unchanged: follow the level the user picks, so that
        // undocking later restores it.
        return lit ? .remember(brightness!) : .nothing
    }
}

// Mirroring. A dark panel is still a display to macOS: in extended mode the
// cursor and windows wander onto it, and if it is the main display it keeps
// the menu bar, the Dock and every window. Mirroring it to an external display
// makes that one main and leaves the panel no screen of its own.
struct Mirroring {
    /// Tries at one target before giving up, so that a mirror macOS refuses,
    /// or accepts without the panel joining it, does not reconfigure the
    /// displays on every poll. Five polls cover a display still settling
    /// after a plug-in; docking changing and a wake allow five more. Counted
    /// for each target, so a target that changes back and forth does not
    /// start the count over.
    static let attempts = 5

    struct External: Equatable {
        let id: UInt32
        let main: Bool
        let asleep: Bool
        /// It shows another external display's picture, at the user's
        /// choice: not a display the panel can mirror.
        let mirrorsAnother: Bool
        let pixels: Int
    }

    private var tries: [UInt32: Int] = [:]
    private var docked: Bool?

    /// The display to mirror the panel to now, if any: while docked and the
    /// panel is in no mirror set. Every reconfiguration moves windows, so the
    /// mirror follows only the displays, never the panel's brightness, which
    /// macOS relights over and over. A mirror in place, the user's or the
    /// service's, is left as it is, docked or not. In particular, a monitor
    /// switched off into standby stays online and counts as unplugged: the
    /// panel is relit still mirrored, showing the whole desktop, scaled, and
    /// nothing moves now or when the monitor comes back. Unplugging dissolves
    /// the mirror by itself. Nothing at logout: macOS undoes the service's
    /// mirror as it exits.
    /// An inactive panel in no mirror set has its lid shut: it is no screen
    /// already, and mirroring it would only reconfigure the displays.
    /// `woke`: after wake, a display that refused while settling may not now.
    mutating func next(docked now: Bool, panelInMirrorSet: Bool, panelActive: Bool, externals: [External],
                       woke: Bool = false, loggingOut: Bool = false) -> UInt32? {
        if loggingOut { return nil }
        if now != docked || woke || panelInMirrorSet { tries = [:] }
        docked = now
        guard now, panelActive, !panelInMirrorSet, let next = Mirroring.target(externals) else { return nil }
        guard tries[next, default: 0] < Mirroring.attempts else { return nil }
        tries[next, default: 0] += 1
        return next
    }

    /// The display the panel mirrors: the main one if it is external, so
    /// that nothing moves; else the largest, which becomes main and gets the
    /// menu bar and the Dock; the first on a tie. Never an asleep one, nor one
    /// that itself mirrors another.
    static func target(_ externals: [External]) -> UInt32? {
        let candidates = externals.filter { !$0.asleep && !$0.mirrorsAnother }
        if let main = candidates.first(where: \.main) { return main.id }
        return candidates.reduce(nil as External?) { best, next in
            best.map { next.pixels > $0.pixels ? next : $0 } ?? next
        }?.id
    }
}

/// The level to restore on undock, from the saved file's text.
enum SavedLevel {
    /// Used when nothing usable was saved: bright enough to see, not glaring.
    static let fallback: Float = 0.6

    static func parse(_ text: String?) -> Float {
        guard let text,
              let value = Float(text.trimmingCharacters(in: .whitespacesAndNewlines)),
              value > Policy.darkLevel
        else { return fallback }
        return min(value, 1.0)
    }
}

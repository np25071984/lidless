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

    /// Set when mirroring the panel failed; cleared when docking changes.
    var mirrorFailed = false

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
            mirrorFailed = false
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
extension Policy {
    struct External: Equatable {
        let id: UInt32
        let main: Bool
        let asleep: Bool
        let pixels: Int
    }

    /// Whether the service mirrors the panel now: while docked and the panel
    /// is in no mirror set. One the user set up, either way round, is left as
    /// it is. Not at logout, and not again after a failure until docking
    /// changes, so a refused mirror is not retried on every poll.
    func mirrors(docked: Bool, panelInMirrorSet: Bool) -> Bool {
        docked && !panelInMirrorSet && !loggingOut && !mirrorFailed
    }

    /// The display the panel mirrors: the main one if it is external, so
    /// that nothing moves; else the largest, which becomes main and gets the
    /// menu bar and the Dock; the first on a tie. Never an asleep one.
    static func mirrorTarget(_ externals: [External]) -> UInt32? {
        let awake = externals.filter { !$0.asleep }
        if let main = awake.first(where: \.main) { return main.id }
        return awake.reduce(nil as External?) { best, next in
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

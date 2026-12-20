// What the service does with the built-in panel on each check.

import Testing
@testable import lidless

@Suite("Policy")
struct PolicyTests {
    /// A policy that has already seen one check.
    func seen(docked: Bool) -> Policy {
        var policy = Policy()
        _ = policy.next(docked: docked, brightness: docked ? 0 : 0.7)
        return policy
    }

    @Test("first check undocked with the panel lit: keep the user's level and remember it")
    func firstUndockedLit() {
        var policy = Policy()
        #expect(policy.next(docked: false, brightness: 0.7) == .remember(0.7))
    }

    @Test("first check undocked with the panel dark: an earlier run stopped while docked, so relight it")
    func firstUndockedDark() {
        var policy = Policy()
        #expect(policy.next(docked: false, brightness: 0) == .light)
    }

    @Test("an unreadable level counts as dark, so the panel is not left black")
    func unreadableIsDark() {
        var policy = Policy()
        #expect(policy.next(docked: false, brightness: nil) == .light)
    }

    @Test("first check docked: darken")
    func firstDocked() {
        var policy = Policy()
        #expect(policy.next(docked: true, brightness: 0.7) == .darken)
    }

    @Test("plugging in darkens, unplugging relights")
    func transitions() {
        var policy = seen(docked: false)
        #expect(policy.next(docked: true, brightness: 0.7) == .darken)
        #expect(policy.next(docked: false, brightness: 0) == .light)
    }

    @Test("docked and unchanged: a level set by hand, or by macOS's own rules, is not fought")
    func dockedSteady() {
        var policy = seen(docked: true)
        #expect(policy.next(docked: true, brightness: 0.4) == .nothing)
    }

    @Test("after wake or a power source change while docked, darken again, keeping the level noted on docking: macOS relit the panel itself")
    func reassertDocked() {
        var policy = seen(docked: true)
        #expect(policy.next(docked: true, brightness: 0.0625, reassert: true) == .darkenAgain)
    }

    @Test("after login while docked, darken again: macOS relights the panel as the session loads")
    func reassertAfterStart() {
        var policy = Policy()
        #expect(policy.next(docked: true, brightness: 0.5) == .darken)
        #expect(policy.next(docked: true, brightness: 0.5, reassert: true) == .darkenAgain)
    }

    @Test("after wake while docked, a panel lit by hand is darkened too: to keep it lit, stop the service")
    func reassertHandLit() {
        var policy = seen(docked: true)
        _ = policy.next(docked: true, brightness: 0.7)
        #expect(policy.next(docked: true, brightness: 0.7, reassert: true) == .darkenAgain)
    }

    @Test("docking again starts dark, whatever was lit by hand during the last dock")
    func redockStartsDark() {
        var policy = seen(docked: true)
        _ = policy.next(docked: true, brightness: 0.7)
        _ = policy.next(docked: false, brightness: 0.7)
        #expect(policy.next(docked: true, brightness: 0.7) == .darken)
        #expect(policy.next(docked: true, brightness: 0.6, reassert: true) == .darkenAgain)
    }

    @Test("a reassert with the panel still dark does nothing: no write, no log line")
    func reassertAlreadyDark() {
        var policy = seen(docked: true)
        #expect(policy.next(docked: true, brightness: 0, reassert: true) == .nothing)
    }

    @Test("after wake while undocked, the panel is left alone")
    func reassertUndocked() {
        var policy = seen(docked: false)
        #expect(policy.next(docked: false, brightness: 0.7, reassert: true) == .remember(0.7))
    }

    @Test("undocked and unchanged: follow the user's level so undocking restores it")
    func undockedSteady() {
        var policy = seen(docked: false)
        #expect(policy.next(docked: false, brightness: 0.3) == .remember(0.3))
    }

    @Test("undocked and dimmed to dark by hand: nothing to remember, and not relit")
    func undockedDimmedByHand() {
        var policy = seen(docked: false)
        #expect(policy.next(docked: false, brightness: 0.02) == .nothing)
    }

    @Test("an awake external display is docked")
    func dockingAwake() {
        #expect(Policy.docking([(builtin: true, asleep: false), (builtin: false, asleep: false)], screensAsleep: false))
    }

    @Test("an external display asleep on display sleep is still docked: display sleep is not unplugging")
    func dockingDisplaySleep() {
        #expect(Policy.docking([(builtin: true, asleep: false), (builtin: false, asleep: true)], screensAsleep: true))
    }

    @Test("an external display asleep without display sleep has been switched off into standby: undocked")
    func dockingStandby() {
        #expect(!Policy.docking([(builtin: true, asleep: false), (builtin: false, asleep: true)], screensAsleep: false))
    }

    @Test("only the built-in display online is undocked, display sleep or not")
    func dockingBuiltinOnly() {
        #expect(!Policy.docking([(builtin: true, asleep: false)], screensAsleep: false))
        #expect(!Policy.docking([(builtin: true, asleep: true)], screensAsleep: true))
    }

    @Test("the state seen is recorded for the next check")
    func records() {
        var policy = Policy()
        #expect(policy.docked == nil)
        _ = policy.next(docked: true, brightness: 0.5)
        #expect(policy.docked == true)
    }

    @Test("stopping while docked relights the panel, which nothing else would on undock")
    func stopDockedRelights() {
        #expect(seen(docked: true).relightsOnStop)
    }

    @Test("stopping while undocked leaves the panel as it is")
    func stopUndocked() {
        #expect(!seen(docked: false).relightsOnStop)
    }

    @Test("at logout the panel is left alone: lighting it while macOS switches to the login window can freeze the Mac")
    func logout() {
        var policy = seen(docked: true)
        policy.loggingOut = true
        #expect(!policy.relightsOnStop)
        #expect(policy.next(docked: false, brightness: 0) == .nothing)
        #expect(policy.next(docked: true, brightness: 0.0625, reassert: true) == .nothing)
    }

    @Test("a cancelled logout acts as before")
    func logoutCancelled() {
        var policy = seen(docked: true)
        policy.loggingOut = true
        policy.loggingOut = false
        #expect(policy.relightsOnStop)
        #expect(policy.next(docked: false, brightness: 0) == .light)
    }
}

@Suite("Mirroring")
struct MirroringTests {
    func external(_ id: UInt32, main: Bool = false, asleep: Bool = false, mirrorsAnother: Bool = false,
                  pixels: Int = 2560 * 1440) -> Mirroring.External {
        .init(id: id, main: main, asleep: asleep, mirrorsAnother: mirrorsAnother, pixels: pixels)
    }

    /// One external display, 2; docked, and the panel not mirrored, unless said.
    func next(_ mirroring: inout Mirroring, docked: Bool = true, inSet: Bool = false, active: Bool = true,
              woke: Bool = false, externals: [Mirroring.External]? = nil) -> UInt32? {
        mirroring.next(docked: docked, panelInMirrorSet: inSet, panelActive: active || inSet,
                       externals: externals ?? [external(2, main: true)], woke: woke)
    }

    /// A service that has tried and given up.
    func gaveUp() -> Mirroring {
        var mirroring = Mirroring()
        for _ in 0..<Mirroring.attempts { _ = next(&mirroring) }
        return mirroring
    }

    @Test("docked and the panel in no mirror set: mirror it, so the cursor and windows cannot go onto the dark panel")
    func mirrorsWhenDocked() {
        var mirroring = Mirroring()
        #expect(next(&mirroring) == 2)
    }

    @Test("undocked: no mirror, there is nothing to mirror to")
    func notUndocked() {
        var mirroring = Mirroring()
        #expect(next(&mirroring, docked: false) == nil)
    }

    @Test("a mirror in place, the user's or the service's, either way round: leave it")
    func leavesMirror() {
        var mirroring = Mirroring()
        #expect(next(&mirroring, inSet: true) == nil)
    }

    @Test("undocked by standby with the mirror still in place: leave it, so the relit panel shows the desktop and nothing moves")
    func keepsMirrorOnStandby() {
        var mirroring = Mirroring()
        _ = next(&mirroring)
        #expect(next(&mirroring, docked: false, inSet: true) == nil)
        #expect(next(&mirroring, inSet: true) == nil)
    }

    @Test("separated while docked, by the user or by macOS: mirror again")
    func remirrorsWhileDocked() {
        var mirroring = Mirroring()
        _ = next(&mirroring)
        _ = next(&mirroring, inSet: true)
        #expect(next(&mirroring) == 2)
    }

    @Test("logging out: no mirror; macOS undoes the service's own as it exits")
    func notLoggingOut() {
        var mirroring = Mirroring()
        #expect(mirroring.next(docked: true, panelInMirrorSet: false, panelActive: true, externals: [external(2)],
                               loggingOut: true) == nil)
    }

    @Test("a mirror that fails, or succeeds without the panel joining it, is tried a few times, not on every poll")
    func givesUp() {
        var mirroring = Mirroring()
        for _ in 0..<Mirroring.attempts { #expect(next(&mirroring) == 2) }
        #expect(next(&mirroring) == nil)
    }

    @Test("after giving up, a wake tries again: a display that refused while settling may not now")
    func wakeRetries() {
        var mirroring = gaveUp()
        #expect(next(&mirroring, woke: true) == 2)
    }

    @Test("after giving up, undocking and docking again tries again")
    func dockingChangeRetries() {
        var mirroring = gaveUp()
        _ = next(&mirroring, docked: false)
        #expect(next(&mirroring) == 2)
    }

    @Test("after giving up, a new target tries again: one display refusing says nothing about another")
    func newTargetRetries() {
        var mirroring = gaveUp()
        #expect(next(&mirroring, externals: [external(2), external(3, main: true)]) == 3)
    }

    @Test("a target that changes back and forth keeps its count, so the displays are not reconfigured on every poll")
    func alternatingTargetGivesUp() {
        var mirroring = Mirroring()
        let two = [external(2, main: true), external(3)]
        let three = [external(2, main: true, asleep: true), external(3)]
        for _ in 0..<Mirroring.attempts {
            #expect(next(&mirroring, externals: two) == 2)
            #expect(next(&mirroring, externals: three) == 3)
        }
        #expect(next(&mirroring, externals: two) == nil)
        #expect(next(&mirroring, externals: three) == nil)
    }

    @Test("the lid shut: the panel is inactive and already no screen; mirroring it would only reconfigure the displays")
    func notLidShut() {
        var mirroring = Mirroring()
        #expect(next(&mirroring, active: false) == nil)
    }

    @Test("a mirror that took resets the count, so a later separation is mended again")
    func successResets() {
        var mirroring = Mirroring()
        for _ in 1..<Mirroring.attempts { _ = next(&mirroring) }
        _ = next(&mirroring, inSet: true)
        for _ in 0..<Mirroring.attempts { #expect(next(&mirroring) == 2) }
    }

    @Test("the main display is external: mirror that one, so nothing moves")
    func targetsMain() {
        #expect(Mirroring.target([external(2, pixels: 3840 * 2160), external(3, main: true)]) == 3)
    }

    @Test("the panel is main: mirror the largest external display, which gets the menu bar and the Dock")
    func targetsLargest() {
        #expect(Mirroring.target([external(2), external(3, pixels: 3840 * 2160), external(4)]) == 3)
    }

    @Test("equal sizes: the first")
    func targetsFirstOnTie() {
        #expect(Mirroring.target([external(2), external(3)]) == 2)
    }

    @Test("never an asleep display: mirroring to one would leave nothing to see")
    func skipsAsleep() {
        #expect(Mirroring.target([external(2, main: true, asleep: true), external(3)]) == 3)
        #expect(Mirroring.target([external(2, asleep: true)]) == nil)
    }

    @Test("never a display that mirrors another: macOS refuses it; the one it mirrors is the target")
    func skipsMirrors() {
        #expect(Mirroring.target([external(2), external(3, mirrorsAnother: true, pixels: 3840 * 2160)]) == 2)
    }

    @Test("no external display: no target")
    func noTarget() {
        #expect(Mirroring.target([]) == nil)
    }
}

@Suite("Saved level")
struct SavedLevelTests {
    @Test("a saved level is restored, whitespace and all")
    func parses() {
        #expect(SavedLevel.parse("0.42\n") == 0.42)
    }

    @Test("nothing saved, garbage, or a dark level falls back, so undocking never restores black",
          arguments: [nil, "", "bright", "0", "0.05", "-1"])
    func fallsBack(text: String?) {
        #expect(SavedLevel.parse(text) == SavedLevel.fallback)
    }

    @Test("a level above full is capped")
    func caps() {
        #expect(SavedLevel.parse("1.7") == 1.0)
    }
}

import Foundation

/// How often background work runs. Things only the open panel shows slow down while it is
/// closed, so an idle NotchHub barely wakes the Mac.
public enum Schedules {
    /// CPU, memory, battery and network: only the System card shows them.
    public static func systemSample(visible: Bool) -> Double { visible ? 2 : 15 }

    /// Review requests and CI: alerts still arrive while closed, a little later.
    public static func githubPoll(panelOpen: Bool) -> Double { panelOpen ? 60 : 180 }
}

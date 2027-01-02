import os

/// Console's logs, readable in Console.app or with `log stream --predicate 'subsystem == "systems.visual.console"'`.
/// One category per area, so a problem can be followed without noise.
public enum Log {
    public static let panel = Logger(subsystem: subsystem, category: "panel")
    public static let stim = Logger(subsystem: subsystem, category: "stim")
    public static let settings = Logger(subsystem: subsystem, category: "settings")
    public static let storage = Logger(subsystem: subsystem, category: "storage")
    public static let camera = Logger(subsystem: subsystem, category: "camera")
    public static let phone = Logger(subsystem: subsystem, category: "phone")
    public static let update = Logger(subsystem: subsystem, category: "update")

    private static let subsystem = "systems.visual.console"
}

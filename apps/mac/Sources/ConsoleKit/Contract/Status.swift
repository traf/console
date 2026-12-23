/// What the menu bar icon shows while a utility is doing something: a small badge of `icon` on the logo.
public struct Status: Equatable, Sendable {
    public let icon: Icon
    /// How strongly it's shown: Stim is on, or Stim+, which keeps a closed Mac running.
    public var tone = Tone.on
    /// Read by VoiceOver after "Console", such as "Stim is on".
    public let label: String

    public enum Tone: Sendable { case on, strong }

    public init(icon: Icon, label: String, tone: Tone = .on) {
        self.icon = icon
        self.label = label
        self.tone = tone
    }
}

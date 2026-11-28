/// The agent skill that ships inside the binary, so `xcslot skill` works from a Homebrew install with no resource
/// bundle beside it. `skills/xcslot/SKILL.md` is the single source; the package embeds it at build time.
package enum AgentSkill {
    /// The skill's text.
    package static var text: String {
        String(decoding: PackageResources.SKILL_md, as: UTF8.self)
    }
}

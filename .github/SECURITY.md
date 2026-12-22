# Security

Please [report vulnerabilities privately](https://github.com/traf/console/security/advisories/new), not in a public issue. Only the latest release gets fixes.

The parts that matter most:

- **Stim+ helper** (`Sources/Utilities/Stim/Helper`) runs as root. It accepts only Console signed by the same team, and only turns sleep on or off
- **Updater** (`Sources/Console/App/Updater.swift`) installs only notarized builds signed by the same team
- **Storage** (`Sources/Utilities/Storage`) deletes files

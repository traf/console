# Contributing

Bug fixes and small improvements are welcome. For a new feature, [open an issue](https://github.com/traf/console/issues/new/choose) first so we can agree on it.

1. Fork the repo and make your change. [AGENTS.md](../AGENTS.md) has the structure, style and rules, for people and coding agents alike
2. Run `scripts/build.sh` to try it, and `scripts/check.sh` before you push
3. Add one short bullet to [CHANGELOG.md](../CHANGELOG.md) if users would notice, starting with Added, Improved, Changed, Fixed or Removed
4. Open a pull request with one change in it, and a screenshot if it's visible

Found a security problem? [Report it privately](https://github.com/traf/console/security/advisories/new), not in an issue.

You're responsible for what you submit, however it was written. Contributions are under the [MIT licence](../LICENSE).

## Build it yourself

```bash
git clone https://github.com/traf/console.git
cd console && scripts/build.sh
```

Needs Xcode 26. Stim+ also needs an Apple Development certificate.

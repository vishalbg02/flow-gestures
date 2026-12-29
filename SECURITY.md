# Reporting a security concern

Security fixes go into the newest release. If an unexpected gesture can change a device or run an action, pause FLOW or quit it before investigating. Leave macOS privacy and security protections enabled.

Report it privately with [Security → Report a vulnerability](https://github.com/vishalbg02/flow-gestures/security/advisories/new) on GitHub. Avoid public issues, pull requests and discussions for sensitive reports.

Include the build number or commit, macOS version, chip family, feature, expected result and observed effect. State whether live gestures, sound controls or Accessibility were enabled. Use a minimal example with fictional app names and safe test actions. Remove tokens, raw trackpad traces, personal configuration, links containing private information and screenshots of unrelated apps.

Maintainers should reproduce the behavior with isolated fixtures, add a regression test, check affected build paths and coordinate disclosure with the reporter. The [source inventory](Documentation/Planning/Source-Inventory.md) describes the system interfaces and external services involved.

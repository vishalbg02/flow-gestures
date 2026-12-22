# Reporting a security concern

This project is in private development. It has no supported public release yet. If an unexpected gesture can change a device or run an action, pause FLOW or quit it before investigating. Leave macOS privacy and security protections enabled.

Contact the repository owner privately through the channel used to arrange project access. If GitHub displays **Security → Report a vulnerability** on the repository, that private form is also suitable. Avoid public issues, pull requests and discussions for sensitive reports. A verified private reporting channel must be in place before public launch.

Include the build number or commit, macOS version, chip family, feature, expected result and observed effect. State whether live gestures, sound controls or Accessibility were enabled. Use a minimal example with fictional app names and safe test actions. Remove tokens, raw trackpad traces, personal configuration, links containing private information and screenshots of unrelated apps.

Maintainers should reproduce the behavior with isolated fixtures, add a regression test, check affected build paths and coordinate disclosure with the reporter. The [source inventory](Documentation/Planning/Source-Inventory.md) describes the system interfaces and external services involved.

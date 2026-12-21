---
status: In Progress
priority: Medium
component: "`tasks/main.yml`, `defaults/main.yml`, `meta/argument_specs.yml`, `README.md`, `molecule/default`, `molecule/agent`"
related: [ARDS-013, ARDS-014]
---

# [ARDS-019] Install Node.js and npm, on request

## Summary

As the operator of a dev host whose coding agent runs on the host, I want the role to install Node.js with `npm` and `npx`, on request, so that agent tooling that ships as an npm package runs there without a toolchain set up by hand.

## Description

The coding agent runs on the host and drives containers from outside. Some of its tooling ships only through npm: [Sandcastle](https://www.npmjs.com/package/@ai-hero/sandcastle) (`@ai-hero/sandcastle`, 0.20.0 on 2026-12-21) runs coding agents in sandboxes and is installed with `npm install --save-dev @ai-hero/sandcastle` and `npx @ai-hero/sandcastle init`. A consumer's dev host has Docker but no `node`, `npm` or `npx` (checked on 2026-12-21), so the install fails.

The defaults say project toolchains belong in each workspace's `.devcontainer`, not on the host. Node.js here is not a project's toolchain: it is the runtime of host-side agent tooling, like `gh` (ARDS-014) and Claude Code (ARDS-013), which the role installs on request for the same reason.

*Source: NodeSource, Node.js 24.* Node.js comes from NodeSource's apt repository, through the shared `tasks/apt_repo.yml`, like `gh` and Claude Code:

- Key: `https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key`, ASCII-armored
- Repository: `https://deb.nodesource.com/node_<major>.x`, suite `nodistro`, component `main`, package `nodejs`
- `nodejs` 24.24.0-1nodesource1 is the current package (checked on 2026-12-21). It ships `npm` and `npx`: it `Provides: npm`.

Why 24, and why not Debian (facts checked on 2026-12-21):

- Sandcastle declares no `engines` field. Its bundled dependencies need Node.js 20.18.1 or later (undici 7.30.5: `>=20.18.1`; `@clack/prompts` 1.x: `>= 20.12.0`). Its own CI tests Node.js 22 and 24 only.
- Debian 13 ships `nodejs` 20.19.2. That meets the declared minimums, but Node.js 20 left upstream support on 2026-04-30 and Sandcastle never tests it.
- Node.js 24 is in maintenance LTS until 2028-04-30 and is in Sandcastle's CI matrix. Node.js 22 ends on 2027-04-30. Node.js 26 is active LTS but untested by Sandcastle.

The major version is a variable, `dev_stack_nodejs_major`, which the repository URI uses, as `dev_stack_claude_code_channel` does for Claude Code. An operator moves to the next LTS by changing it.

*A host that already has Debian's `nodejs` and `npm`.* NodeSource's `nodejs` conflicts with Debian's `npm` package. apt removes Debian's `npm` and puts NodeSource's `nodejs` in place of Debian's. The role allows that and adds no removal task of its own.

*Proxy and CA.* Node.js does not read the system trust store by default. Behind a TLS-inspecting proxy, `npm` and `npx` need `NODE_EXTRA_CA_CERTS` in the user's environment, as Claude Code does. The role sets neither proxy nor CA; the README says so.

## Acceptance criteria

- [ ] `dev_stack_install_nodejs` (default `false`) installs `nodejs` from NodeSource's apt repository through `tasks/apt_repo.yml`.
- [ ] `dev_stack_nodejs_major` (default `24`) sets the major version in the repository URI. The defaults state why NodeSource and why 24.
- [ ] `node`, `npm` and `npx` are on the `PATH` of `dev_stack_user`, and each prints a version.
- [ ] `meta/argument_specs.yml` and the README's variable table name both new variables.
- [ ] The README's paragraph on apt repositories behind a proxy names NodeSource's repository. It says that `npm` and `npx` need `NODE_EXTRA_CA_CERTS` behind TLS inspection.
- [ ] `molecule/default` turns the flag on. Its verify step asserts that `node --version` starts with `v<dev_stack_nodejs_major>.`, and that `npm --version` and `npx --version` exit 0.
- [ ] `molecule/agent` asserts that `nodejs` is not installed while the flag is off.
- [ ] `scripts/gate` is green: locally `scripts/gate lint shell`, and Molecule in CI.

## UAT

- [ ] On a real host provisioned with `dev_stack_install_nodejs: true`, `npx --yes @ai-hero/sandcastle --help` prints Sandcastle's help.

## Scope Decisions

- **Sandcastle is checked in the UAT, not in Molecule.** A Molecule check would fetch and run an unpinned third-party package on every CI run. The role promises Node.js; Sandcastle is the reason for the item, not part of the role's contract.
- **System-wide install only.** apt installs Node.js for every user. A user prefix for npm and `npm install -g` are not part of this item: global installs need root, and Sandcastle installs per project.
- **No removal of Debian's packages.** apt replaces them through the package conflict; a task of its own would add nothing.

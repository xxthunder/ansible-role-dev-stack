---
status: Open
priority: Medium
component: "`tasks/main.yml`, `defaults/main.yml`, `meta/argument_specs.yml`, `README.md`, test scenario"
related: [ARDS-013, ARDS-014]
---

# [ARDS-019] Install Node.js and npm, on request

## Summary

As the operator of a dev host whose coding agent runs on the host, I want the role to install Node.js with `npm` and `npx`, on request, so that agent tooling that ships as an npm package runs there without a toolchain set up by hand.

## Description

The coding agent runs on the host and drives containers from outside. Some of its tooling ships only through npm: [Sandcastle](https://www.npmjs.com/package/@ai-hero/sandcastle) (`@ai-hero/sandcastle`, 0.20.0 on 2026-12-21) runs coding agents in sandboxes and is installed with `npm install --save-dev @ai-hero/sandcastle` and `npx @ai-hero/sandcastle init`. A consumer's dev host has Docker but no `node`, `npm` or `npx` (checked on 2026-12-21), so the install fails.

The defaults say project toolchains belong in each workspace's `.devcontainer`, not on the host. Node.js here is not a project's toolchain: it is the runtime of host-side agent tooling, like `gh` (ARDS-014) and Claude Code (ARDS-013), which the role installs on request for the same reason.

*Sources.* Two candidates:

- **Debian's own packages**: `nodejs` 20.19.2 and `npm` 9.2.0 in Debian 13 (checked on 2026-12-21). No extra repository, security updates through Debian. Node.js 20 ended upstream support in April 2026; Debian maintains its package for the release.
- **NodeSource's apt repository** (`deb.nodesource.com`): a current LTS line, through the shared `tasks/apt_repo.yml` (ARDS-014) like `gh` and Claude Code.

Sandcastle's package declares no `engines` field, so the minimum Node.js version it needs is not stated; it has to be tried.

## Acceptance criteria

- [ ] `dev_stack_install_nodejs` (default `false`) installs Node.js with `npm` and `npx` for the login user; `node --version`, `npm --version` and `npx --version` print a version
- [ ] The source (Debian or NodeSource) and, for NodeSource, the major version are chosen and stated in the defaults with the reason
- [ ] `npx @ai-hero/sandcastle --help` runs on a host provisioned by the role
- [ ] `meta/argument_specs.yml` and the README name the new variable
- [ ] The test scenario covers the flag turned on; `scripts/gate` is green

## Open questions

- Does Sandcastle run on Node.js 20, or does it need a newer line? That decides between Debian and NodeSource.

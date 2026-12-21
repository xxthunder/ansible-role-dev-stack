---
status: Done (2026-12-21)
priority: Medium
component: "`tasks/main.yml`, `defaults/main.yml`, `meta/argument_specs.yml`, `README.md`, `molecule/default`, `molecule/agent`"
related: [ARDS-013, ARDS-014]
---

# [ARDS-019] Install Node.js and Bubblewrap, on request, for host-side agent tooling

## Summary

As the operator of a dev host whose coding agent runs on the host, I want the role to install Node.js with `npm` and `npx`, and Bubblewrap, each on request, so that agent tooling that ships as an npm package runs there without a toolchain set up by hand, and can run its agents in a native sandbox.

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

*Bubblewrap.* Sandcastle runs each agent in a sandbox provider. On Linux its recommended one is `bwrap()`, its native sandbox provider, which runs the agent under Bubblewrap ([Kinds of sandbox](https://github.com/mattpocock/sandcastle/blob/main/docs/guide/kinds-of-sandbox.md), read on 2026-12-21). The agent uses the host's own tools, read-only, and needs no image and no daemon. It can write only the repository, a private temp directory and a private home; the user's home, SSH keys, agent logins and other repositories stay hidden, and it sees only the environment variables Sandcastle passes in, so the forwarded agent socket stays outside. It has its own PID namespace. On Linux it is as strong as a runc container, which is what Docker runs there. The network stays open, including the host's localhost; `bwrap()` has no option to close it, `docker()` and `podman()` do.

Bubblewrap comes from Debian's own `bubblewrap` package: no third-party repository is needed. It needs unprivileged user namespaces, which Debian 13 allows by default (`kernel.unprivileged_userns_clone=1`); Ubuntu 24.04 blocks them through AppArmor, but the role supports only trixie. Claude Code's own Bash sandbox also uses Bubblewrap, together with `socat` ([sandbox setup](https://code.claude.com/docs/en/sandbox-setup)); inside Sandcastle that sandbox is turned off, because Bubblewrap already is the boundary.

*A host that already has Debian's `nodejs` and `npm`.* NodeSource's `nodejs` conflicts with Debian's `npm` package. apt removes Debian's `npm` and puts NodeSource's `nodejs` in place of Debian's. The role allows that and adds no removal task of its own.

*Proxy and CA.* Node.js does not read the system trust store by default. Behind a TLS-inspecting proxy, `npm` and `npx` need `NODE_EXTRA_CA_CERTS` in the user's environment, as Claude Code does. The role sets neither proxy nor CA; the README says so.

## Acceptance criteria

- [x] `dev_stack_install_nodejs` (default `false`) installs `nodejs` from NodeSource's apt repository through `tasks/apt_repo.yml`.
- [x] `dev_stack_nodejs_major` (default `24`) sets the major version in the repository URI. The defaults state why NodeSource and why 24.
- [x] `node`, `npm` and `npx` are on the `PATH` of `dev_stack_user`, and each prints a version.
- [x] `dev_stack_install_bubblewrap` (default `false`) installs Debian's `bubblewrap` package. The defaults state why: the native sandbox of host-side agent tooling.
- [x] `meta/argument_specs.yml` and the README's variable table name every new variable: the two flags, the major version, and NodeSource's key URL and repository URI, which follow the pattern of gh and Claude Code.
- [x] The README says that Bubblewrap needs unprivileged user namespaces, which Debian 13 allows by default.
- [x] The README's paragraph on apt repositories behind a proxy names NodeSource's repository. It says that `npm` and `npx` need `NODE_EXTRA_CA_CERTS` behind TLS inspection.
- [x] `molecule/default` turns both flags on. Its verify step asserts that `node --version` starts with `v<dev_stack_nodejs_major>.`, that `npm --version` and `npx --version` exit 0, and that `bwrap --version` exits 0.
- [x] `molecule/agent` asserts that neither `nodejs` nor `bubblewrap` is installed while the flags are off.
- [x] `scripts/gate` is green: locally `scripts/gate lint shell`, and Molecule in CI.

## UAT

On a real host provisioned with `dev_stack_install_nodejs: true` and `dev_stack_install_bubblewrap: true`, as `dev_stack_user`:

- [x] `bwrap --unshare-all --ro-bind / / true` exits 0.
- [x] In a scratch repository, `npx @ai-hero/sandcastle init` with Claude Code and Bubblewrap writes `.sandcastle/`.
- [x] One small Sandcastle run under `bwrap()`, with the agent's login in `.sandcastle/.env`, brings back a commit.

## Scope Decisions

- **Sandcastle is checked in the UAT, not in Molecule.** A Molecule check would fetch and run an unpinned third-party package on every CI run. The role promises Node.js; Sandcastle is the reason for the item, not part of the role's contract.
- **System-wide install only.** apt installs Node.js for every user. A user prefix for npm and `npm install -g` are not part of this item: global installs need root, and Sandcastle installs per project.
- **Bubblewrap joined while In Progress.** Sandcastle's recommended sandbox provider on Linux needs it, and the UAT runs Sandcastle anyway, so it comes with this item rather than a second one (author, 2026-12-21).
- **Bubblewrap has its own flag.** One flag per tool, on request, like `gh`, `tea` and Claude Code. A shared Sandcastle flag would put Sandcastle into the role's contract.
- **No `socat`.** Only Claude Code's own Bash sandbox needs it, and nothing asks for that sandbox now.
- **Molecule checks the package, the UAT the sandbox.** Molecule's containers normally block the user namespaces Bubblewrap creates, so a real `bwrap` run there would fail for reasons outside the role.
- **No sysctl task.** Debian 13 allows unprivileged user namespaces by default; the role supports only trixie.
- **Enabling the flags on a host is the consumer's step.** The inventory that turns them on lives in the consuming repository, before the UAT.
- **No removal of Debian's packages.** apt replaces them through the package conflict; a task of its own would add nothing.

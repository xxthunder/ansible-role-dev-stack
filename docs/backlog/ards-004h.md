# [ARDS-004h] ✅ DONE - The Docker path fails on a minimal host: `deb822_repository` needs `python3-debian`

**Status**: Done (2026-12-18)
**Priority**: Medium
**Component**: `tasks/main.yml` (Docker block), test scenario

**Summary**:
As a user installing Docker on a minimal host, I want the role to add the Docker apt repository
without a module dependency I have to install first.

**Description**:
`ansible.builtin.deb822_repository` needs `python3-debian` on the target and does not install
it by default. The Debian 13 cloud image brings it in as a dependency of `reportbug`, so
the original host had it; minimal images do not. On the Debian 13 and Ubuntu 24.04 test
images the task fails with "python3-debian is not installed, and install_python_debian is
False". No scenario runs the Docker path — all of them set
`dev_stack_install_docker: false` — so CI never saw it. Found by the red run of
[ARDS-003](ards-003.md).

Seen on a real host on 2026-12-17: dev_stack v1.9.0 with `--runtime=docker` on a fresh WSL
distro failed at "Add the Docker apt repository" with "No module named 'debian'".

**Scope Decisions**:
- **Docker moves onto the shared `tasks/apt_repo.yml`** (Q&A 2026-12-17). One path for every
  third-party apt repository: it installs `python3-debian` and fetches the key with `curl` as
  the connecting user, so the Docker key also arrives behind a TLS-inspecting proxy. This
  reverses the decision "Docker stays out" of [ARDS-014](ards-014.md). `apt_repo.yml` takes
  the components (Docker: `stable`) and a list of packages (Docker: `dev_stack_docker_packages`)
  as parameters; the Claude Code and gh callers keep their behaviour. The Docker source keeps
  its name `docker` and its keyring `docker.asc`, so a provisioned host sees no new file.
- **The scenario converges the whole Docker path, dockerd running** (Q&A 2026-12-17). A new
  Molecule scenario `docker` on the privileged systemd Debian 13 image, which lacks
  `python3-debian`; its verify checks the deb822 source, the Docker packages, the service
  enabled and active, and the login user in the `docker` group.
- **Debian 13 only** (Q&A 2026-12-17). The Docker repository URI is Debian's; Ubuntu for the
  Docker path stays with [ARDS-005](ards-005.md).

**Acceptance Criteria**:
- [x] A scenario converges the Docker path on a minimal Debian 13 host
- [x] The role installs `python3-debian` before adding the repository (or sets
      `install_python_debian`)

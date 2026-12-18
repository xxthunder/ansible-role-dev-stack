---
status: Open
priority: Low
component: "`tests/test_role_hygiene.sh`, `scripts/gate`, `README.md`"
---

# [ARDS-018] The hygiene checks parse the tasks instead of grepping them

## Summary

As the maintainer of the role, I want the hygiene checks to read the task files as YAML, so
that a renamed or reformatted task does not break a check or hide a violation.

## Description

`tests/test_role_hygiene.sh` checks these rules about the task files:

- No task touches the user's own `~/.config/systemd/user/ssh-agent.service`.
- No task names a path in the user's `~/.local/bin`, except a `stat`.
- The signing key of an apt repository is downloaded as the connecting user
  (`become: false`), and with curl, not `get_url`.
- Every uv run gets the connecting user's proxy variables through `environment:`, and the
  task that reads those variables runs as the connecting user.
- The ubc download runs as the connecting user, and with curl, not `get_url`.
- The Docker block adds its apt repository through `apt_repo.yml`, not with `get_url`.

It finds a task with `awk`, by its indentation or by its title, and it counts lines with
`grep -c`. That ties each check to the layout of the YAML, not to its meaning:

- A check that cannot find its task sees counts of zero. The Docker check finds the Docker
  block by the title "Install Docker Engine" at column 0. After a rename it fails with
  `got: 0 0`, which does not say that the task was not found.
- A check that expects zero hits can pass on a violation written in another form. The
  `ssh-agent.service` check greps for the path followed by a closing quote; the same path
  written without quotes escapes it.
- Every new check adds another `awk` program that a reader has to work through.

The other two shell tests (`test_agent_selection.sh`, `test_agent_convergence.sh`) test the
zsh logic of `templates/zshenv.j2` against real `ssh-agent` processes. The code under test
is shell, so shell fits them, and they stay out of scope. They render the template with
`sed`, not with Jinja; that is a separate gap, for a later item if it ever causes a miss.

Molecule stays the test framework of the role. pytest is for the static checks only. The
gate already runs its tools through `uvx`, so `uvx --with pyyaml pytest` needs no new setup
on the host or in CI.

Raised in the review of [ARDS-004h](ards-004h.md), pull request
[#14](https://github.com/xxthunder/ansible-role-dev-stack/pull/14), on 2026-12-18.

## Acceptance criteria

- [ ] Each rule listed in the Description is a pytest test that loads the task files with PyYAML.
- [ ] Each test finds its task by the task's content, not by its title or indentation.
- [ ] A test that cannot find its task fails with a message that names the missing task.
- [ ] Each new test fails once against a task file that breaks its rule, before it passes.
- [ ] `scripts/gate shell` runs the pytest tests on the pinned Python, next to the two agent tests.
- [ ] `tests/test_role_hygiene.sh` is removed, and the README names the new tests.
- [ ] CI is green: ansible-lint, the shell tests and Molecule.

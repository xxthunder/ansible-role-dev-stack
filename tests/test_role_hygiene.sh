#!/usr/bin/env bash
# Checks on what the role must never do to files it does not own.
#
#   ./tests/test_role_hygiene.sh
set -uo pipefail

TASKS="$(dirname "$0")/../tasks/main.yml"
APT_REPO="$(dirname "$0")/../tasks/apt_repo.yml"
BUILD="$(dirname "$0")/../tasks/build_prerequisites.yml"
UBC="$(dirname "$0")/../tasks/ubc.yml"
fails=0

check() {
  local name="$1" got="$2" want="$3"
  if [ "$got" = "$want" ]; then echo "  ok   - $name"
  else echo "  FAIL - $name"; echo "         want: $want"; echo "         got:  $got"
       fails=$((fails + 1)); fi
}

echo "== role hygiene =="

# The role extends the stock ssh-agent.service with a drop-in. A user's own
# ~/.config/systemd/user/ssh-agent.service is theirs: never delete it.
check "H1: no task touches the user's own ssh-agent.service" \
  "$(grep -c '\.config/systemd/user/ssh-agent\.service"' "$TASKS")" "0"

# A uv the user installed into ~/.local/bin shadows the role's. It is theirs:
# the role reports it, never removes it. The only task naming the path stats it.
# Comment lines are not tasks.
local_bin=$(cat "$TASKS" "$BUILD" "$UBC" 2>/dev/null | grep -v '^ *#' | grep -c '\.local/bin/')
local_bin_stat=$(cat "$TASKS" "$BUILD" "$UBC" 2>/dev/null | grep -v '^ *#' | grep -B1 '\.local/bin/' | grep -c 'ansible\.builtin\.stat:')
check "H2: no task but a stat names a path in the user's ~/.local/bin (main.yml, build_prerequisites.yml, ubc.yml)" \
  "$((local_bin - local_bin_stat))" "0"

# An apt repository's signing key is fetched as the connecting user: `become` drops
# the user's proxy variables (sudo env_reset), so a root fetch cannot reach the
# download host. Look within that one task only, from its "- name:" line to the
# next one at the same indent.
key_task=$(awk '/^ +- name:/ { if (found) exit; buf="" } { buf = buf $0 "\n" }
  /\{\{ dev_stack_apt_repo_key_url \}\}/ { found=1 }
  END { if (found) printf "%s", buf }' "$APT_REPO" 2>/dev/null)
check "H3: the apt-repository key download runs as the connecting user" \
  "$(printf '%s' "$key_task" | grep -c 'become: false')" "1"

# Python 3.13+ checks X.509 strictly and refuses a TLS-inspecting proxy's CA
# whose Basic Constraints are not marked critical; get_url runs on that Python.
# curl verifies the chain without that check, so the key comes with curl.
check "H4: the apt-repository key download uses curl, not get_url" \
  "$(printf '%s' "$key_task" | grep -c 'ansible\.builtin\.get_url:') $(printf '%s' "$key_task" | grep -c -- '- curl$')" "0 1"

# uv runs as the login user, so `become` drops the connecting user's proxy and CA
# variables. One `become: false` task reads them into dev_stack_connecting_env, and
# every task that runs uv passes them on through `environment:`. At least one uv run
# must exist, or the two counts of zero would pass on a file that does nothing.
uv_runs=$(grep -c '{{ dev_stack_build_uv }}' "$BUILD" 2>/dev/null)
env_lines=$(grep -c 'environment: "{{ dev_stack_connecting_env }}"' "$BUILD" 2>/dev/null)
check "H5: every uv run carries the connecting user's proxy variables" \
  "$([ "$uv_runs" -gt 0 ] && [ "$uv_runs" = "$env_lines" ] && echo paired || echo "uv runs=$uv_runs, environment lines=$env_lines")" "paired"
# The task that reads the environment is the one whose registered result the
# set_fact of dev_stack_connecting_env reads. Task boundary: any "- name:" line,
# at any indent (build_prerequisites.yml has them at column 0).
env_reg=$(awk '/^ *- name:/ { buf="" } { buf = buf $0 "\n" }
  /dev_stack_connecting_env:/ { found=1 }
  found && match($0, /[a-z_0-9]+\.stdout_lines/) { print substr($0, RSTART, RLENGTH - 13); exit }' "$BUILD" 2>/dev/null)
read_task=$(awk -v reg="$env_reg" '/^ *- name:/ { if (found) exit; buf="" } { buf = buf $0 "\n" }
  reg != "" && $0 ~ "register: " reg "$" { found=1 }
  END { if (found) printf "%s", buf }' "$BUILD" 2>/dev/null)
check "H5: the task that reads the environment for dev_stack_connecting_env runs become: false" \
  "$(printf '%s' "$read_task" | grep -c 'become: false')" "1"

# ubc is fetched as the connecting user, for the same reason as the apt key: `become`
# drops the user's proxy variables. A missing tasks/ubc.yml gives an empty task,
# so the count is 0, not 1, and the check fails.
ubc_task=$(awk '/^ +- name:/ { if (found) exit; buf="" } { buf = buf $0 "\n" }
  /\{\{ dev_stack_ubc_url \}\}/ { found=1 }
  END { if (found) printf "%s", buf }' "$UBC" 2>/dev/null)
check "H6: the ubc download runs as the connecting user" \
  "$(printf '%s' "$ubc_task" | grep -c 'become: false')" "1"

# Same Python 3.13+ X.509 reason as H4: the ubc download comes with curl.
check "H7: the ubc download uses curl, not get_url" \
  "$(grep -c 'ansible\.builtin\.get_url:' "$UBC" 2>/dev/null | head -n1 || true) $(printf '%s' "$ubc_task" | grep -c -- '- curl$')" "0 1"

# Docker's key comes with curl through apt_repo.yml for the same reason as H4, and
# the repository comes from there too, which installs python3-debian before
# deb822_repository needs it. The block runs from its "- name:" line at column 0
# to the next one.
docker_task=$(awk '/^- name:/ { if (found) exit; if ($0 ~ /Install Docker Engine/) found=1 }
  found { print }' "$TASKS" 2>/dev/null)
check "H8: the Docker key download uses curl through apt_repo.yml, not get_url" \
  "$(printf '%s\n' "$docker_task" | grep -c 'ansible\.builtin\.get_url:') $(printf '%s\n' "$docker_task" | grep -c 'include_tasks: apt_repo\.yml')" "0 1"

echo
if [ "$fails" -eq 0 ]; then echo "all passed"; else echo "$fails failed"; fi
exit "$fails"

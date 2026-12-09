#!/bin/bash
# codex-swap: skills shared by symlink (H1), hook-trust next step (H2), stale
# marker falls back to primary (M1), JSON-escaped list --json that hides dirs
# `use` would reject, strict `path handoff` flags, remove resets the marker.
. "$(dirname "$0")/lib.sh"
new_home
unset CODEX_HOME
mkdir -p "$HOME/.codex/skills/handoff" "$HOME/.codex/hooks"
printf 'x\n' > "$HOME/.codex/AGENTS.md"
printf 'model = "gpt-6-astra"\n' > "$HOME/.codex/config.toml"

out="$("$CS" add work 2>&1)"
assert_eq "$(readlink "$HOME/.codex-accounts/work/skills")" "$HOME/.codex/skills" "H1: add links skills/ from primary"
assert_eq "$(readlink "$HOME/.codex-accounts/work/hooks")" "$HOME/.codex/hooks" "add links hooks/"
assert_contains "$out" "Trust the overcodex hooks for THIS account" "H2: add prints the per-account hook-trust step"
assert_contains "$out" "Trust all and continue" "H2: names the TUI choice"
assert_absent "$out" "prompts -> " "no prompts link when primary has no prompts/"

# An account Codex already started in has a real skills/ with only .system.
mkdir -p "$HOME/.codex-accounts/old/skills/.system/imagegen"
out="$("$CS" add old 2>&1)"
assert_eq "$(readlink "$HOME/.codex-accounts/old/skills")" "$HOME/.codex/skills" "H1: a Codex-created .system-only skills/ is replaced by the link"
mkdir -p "$HOME/.codex-accounts/mine/skills/my-skill"
out="$("$CS" add mine 2>&1)"
assert_eq "$([ -L "$HOME/.codex-accounts/mine/skills" ] && echo link || echo dir)" "dir" "a skills/ with the user's own skills is left alone"
assert_contains "$out" "leaving as-is" "and reported"

# list --json: valid JSON, escaped, hides names `use` would reject.
mkdir -p "$HOME/.codex-accounts/bad name" "$HOME/.codex-accounts/q\"uote" "$HOME/.codex-accounts/primary"
j="$("$CS" list --json)"
assert_eq "$(printf '%s' "$j" | jq -r 'map(.name) | join(",")')" "primary,mine,old,work" "list --json lists only usable accounts"
assert_eq "$(printf '%s' "$j" | jq -r '.[] | select(.name=="work") | .codexHome')" "$HOME/.codex-accounts/work" "codexHome per account"
json_str_out="$(bash -c ". '$CS'; json_str 'a\"b\\\\c'")"
assert_eq "$(printf '%s' "$json_str_out" | jq -r .)" 'a"b\\c' "json_str escapes quotes and backslashes"
nojq="$(PATH=/usr/bin:/bin bash -c "command() { [ \"\$2\" = jq ] && return 1; builtin command \"\$@\"; }; . '$CS'; json_str 'a\"b\\\\c'")"
assert_eq "$(printf '%s' "$nojq" | jq -r .)" 'a"b\\c' "json_str fallback (no jq) escapes too"

# use / which / stale marker.
"$CS" use work >/dev/null
assert_eq "$("$CS" which | head -n 1)" "work" "which reports the active account"
assert_eq "$("$CS" path handoff --cwd /tmp/x)" "$HOME/.codex-accounts/work/overcodex/handoff-pending-$(printf '%s' /tmp/x | /usr/bin/shasum -a 256 | cut -c1-12).md" "path handoff follows the active account"
assert_eq "$(CODEX_HOME=/elsewhere "$CS" path handoff --cwd /tmp/x | sed 's|/overcodex/.*||')" "/elsewhere" "a running session's CODEX_HOME wins"
mv "$HOME/.codex-accounts/work" "$HOME/work-moved"
assert_eq "$("$CS" which 2>/dev/null | head -n 1)" "primary" "M1: a marker naming a missing dir falls back to primary"
assert_contains "$("$CS" which 2>&1 >/dev/null)" "no longer exists" "M1: which warns about the stale marker"
assert_eq "$("$CS" path handoff --cwd /tmp/x | sed 's|/overcodex/.*||')" "$HOME/.codex" "M1: path handoff resolves primary for a stale marker"
assert_eq "$("$CS" list --json | jq -r '.[] | select(.active) | .name')" "primary" "M1: list marks primary active for a stale marker"
mv "$HOME/work-moved" "$HOME/.codex-accounts/work"

# path handoff flag handling.
"$CS" path handoff --cdw /tmp/x >/dev/null 2>&1; assert_eq "$?" "1" "path handoff rejects an unknown flag"
"$CS" path handoff --cwd >/dev/null 2>&1; assert_eq "$?" "1" "path handoff rejects --cwd without a value"
assert_eq "$("$CS" path handoff --cwd=/tmp/y | sed 's|.*-||')" "$(printf '%s' /tmp/y | /usr/bin/shasum -a 256 | cut -c1-12).md" "--cwd=D form works"

# Primary label (0.3.3): a display name for ~/.codex. The marker, the folders and
# list --json's .name stay "primary", so the codex() wrapper and overclaude are unchanged.
rmdir "$HOME/.codex-accounts/primary"
"$CS" rename primary work >/dev/null 2>&1; assert_eq "$?" "1" "label: refuses a name an account folder already uses"
"$CS" rename primary 'bad name' >/dev/null 2>&1; assert_eq "$?" "1" "label: refuses an invalid name"
"$CS" rename work other >/dev/null 2>&1; assert_eq "$?" "1" "label: only the primary account can be renamed"
assert_contains "$("$CS" rename work other 2>&1)" "only the primary" "label: and says why"
out="$("$CS" rename primary team-main 2>&1)"; assert_eq "$?" "0" "label: rename primary <label> succeeds"
assert_contains "$out" "team-main" "label: rename confirms the new name"
assert_eq "$("$CS" list | grep -c ' team-main ')" "1" "label: list shows the label"
assert_eq "$("$CS" list | grep -c ' primary ')" "0" "label: list no longer shows 'primary'"
j="$("$CS" list --json)"
assert_eq "$(printf '%s' "$j" | jq -r '.[0].name')" "primary" "label: list --json keeps name=primary"
assert_eq "$(printf '%s' "$j" | jq -r '.[0].label')" "team-main" "label: list --json adds .label"
assert_eq "$(printf '%s' "$j" | jq -r '.[] | select(.name=="work") | .label')" "work" "label: other accounts' label = name"
"$CS" use work >/dev/null
out="$("$CS" use team-main 2>&1)"; assert_eq "$?" "0" "label: use <label> works"
assert_eq "$(cat "$HOME/.codex-accounts/.active")" "primary" "label: use <label> writes 'primary' to the marker"
assert_contains "$out" "team-main" "label: use names the label"
assert_eq "$("$CS" which | head -n 1)" "team-main" "label: which shows the label"
"$CS" use work >/dev/null; "$CS" team-main >/dev/null 2>&1
assert_eq "$(cat "$HOME/.codex-accounts/.active")" "primary" "label: bare 'codex-swap <label>' switches"
"$CS" use primary >/dev/null; assert_eq "$?" "0" "label: 'primary' still works as input"
"$CS" add team-main >/dev/null 2>&1; assert_eq "$?" "1" "label: add <label> is refused"
assert_eq "$([ -d "$HOME/.codex-accounts/team-main" ] && echo made || echo none)" "none" "label: and makes no folder"
"$CS" remove team-main --yes >/dev/null 2>&1; assert_eq "$?" "1" "label: remove <label> is refused"
"$CS" rename team-main team-two >/dev/null; assert_eq "$("$CS" which | head -n 1)" "team-two" "label: rename <label> <new> works"
mkdir -p "$HOME/.codex-accounts/team-two"
assert_eq "$("$CS" which | head -n 1)" "primary" "label: a label that collides with a later folder falls back to primary"
assert_eq "$("$CS" list --json | jq -r '[.[] | select(.name=="team-two")] | length')" "1" "label: and the folder account is listed normally"
rmdir "$HOME/.codex-accounts/team-two"
printf 'bad name\n' > "$HOME/.codex-accounts/.primary-name"
assert_eq "$("$CS" which | head -n 1)" "primary" "label: an invalid label file falls back to primary"
"$CS" rename primary team-two >/dev/null
"$CS" rename team-two primary >/dev/null; assert_eq "$?" "0" "label: rename <label> primary clears it"
assert_eq "$([ -f "$HOME/.codex-accounts/.primary-name" ] && echo kept || echo gone)" "gone" "label: clearing removes the label file"
assert_eq "$("$CS" which | head -n 1)" "primary" "label: back to primary after clearing"
"$CS" rename primary team-two >/dev/null
assert_eq "$("$CS" list --json | jq -r 'map(.name) | join(",")')" "primary,mine,old,work" "label: the label file is not listed as an account"
dh() { PYTHONDONTWRITEBYTECODE=1 PYTHONPATH="$REPO/src" "$PY" -c 'from overcodex.doctor import homes; print(",".join(n for n, _ in homes()))'; }
assert_eq "$(dh)" "team-two,mine,old,work" "label: overcodex doctor shows the label"
printf 'work\n' > "$HOME/.codex-accounts/.primary-name"
assert_eq "$(dh)" "primary,mine,old,work" "label: doctor falls back like codex-swap on a colliding label"
"$CS" rename primary team-two >/dev/null
# QA round: odd bytes, case-variant add, broken symlink, reserved names.
printf '\377\376\n' > "$HOME/.codex-accounts/.primary-name"
assert_eq "$("$CS" which 2>&1 | head -n 1)" "primary" "label: non-UTF-8 label file falls back quietly"
assert_eq "$(dh 2>&1)" "primary,mine,old,work" "label: doctor survives a non-UTF-8 label file"
"$CS" rename primary team-two >/dev/null
"$CS" add Team-Two >/dev/null 2>&1; assert_eq "$?" "1" "label: add of a case-variant of the label is refused"
ln -s /nonexistent "$HOME/.codex-accounts/ghost"
"$CS" rename primary ghost >/dev/null 2>&1; assert_eq "$?" "1" "label: refuses a name a broken symlink uses"
printf 'ghost\n' > "$HOME/.codex-accounts/.primary-name"
assert_eq "$("$CS" which | head -n 1),$(dh | cut -d, -f1)" "primary,primary" "label: bash and doctor agree on a broken-symlink collision"
rm "$HOME/.codex-accounts/ghost"
"$CS" rename primary list >/dev/null 2>&1; assert_eq "$?" "1" "label: refuses a subcommand name"
"$CS" rename primary -h >/dev/null 2>&1; assert_eq "$?" "1" "label: refuses a leading -"
"$CS" rename primary team-two >/dev/null

# remove resets the marker even though active_name already falls back.
"$CS" use work >/dev/null
"$CS" remove work --yes >/dev/null
assert_eq "$([ -f "$HOME/.codex-accounts/.active" ] && echo kept || echo reset)" "reset" "remove of the active account clears the marker"

rm -rf "$HOME"
finish

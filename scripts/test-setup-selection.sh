#!/usr/bin/env bash
# Checks that ./setup installs only the skills it is given, and that --uninstall removes only
# what setup made.
# Usage: bash scripts/test-setup-selection.sh   (uses temp folders only)
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/home"
T="$TMP/target"
fail=0

check() { # check <name> <command...>
  local name="$1"; shift
  if "$@"; then echo "ok - $name"; else echo "FAIL - $name"; fail=1; fi
}
run_setup() {
  code=0
  HOME="$TMP/home" bash "$REPO/setup" --host claude --target-dir "$T" "$@" > "$TMP/out" 2>&1 || code=$?
}
installed() { [ "$(ls "$T" | tr '\n' ' ')" = "$1" ]; }
says() { grep -qF -- "$1" "$TMP/out"; }
missing() { [ ! -e "$1" ] && [ ! -L "$1" ]; }

# Bad names change nothing, not even the target folder.
run_setup social nope
check "unknown name exits 1" [ "$code" -eq 1 ]
check "unknown name is reported" says "Unknown skill: 'nope'"
check "unknown name leaves the target alone" missing "$T"
run_setup ""
check "empty name exits 1" [ "$code" -eq 1 ]
check "empty name leaves the target alone" missing "$T"

run_setup "social-plan social"
check "two names in one word exit 1" [ "$code" -eq 1 ]
check "two names in one word leave the target alone" missing "$T"

run_setup social sound
check "two names exit 0" [ "$code" -eq 0 ]
check "only those two are installed" installed "social sound "
run_setup story
check "a later run adds to them" installed "social sound story "

run_setup
check "no names exits 0" [ "$code" -eq 0 ]
check "no names installs every skill" installed "$(ls "$REPO/skills" | tr '\n' ' ')"

run_setup --help
check "help shows how to choose" says "[skill ...]"
check "help lists the skills" says "  store-screenshots"

# ─── Uninstall ───
LINKED="$REPO/skills/story/SKILL.md"

run_setup --uninstall social
check "uninstall one exits 0" [ "$code" -eq 0 ]
check "uninstall one reports it" says "social removed"
check "uninstall one removes it" missing "$T/social"
check "uninstall one keeps the others" [ -L "$T/sound" ]
run_setup --uninstall social
check "uninstall again exits 0" [ "$code" -eq 0 ]
check "uninstall again says it is not installed" says "social is not installed"

# What setup did not make: a folder and a link with a skill's name, and an unrelated skill.
rm "$T/story" "$T/sfx"
mkdir -p "$T/story" "$T/my-skill" "$TMP/mine/skills/sfx"
echo mine | tee "$T/story/SKILL.md" "$T/my-skill/SKILL.md" "$TMP/mine/skills/sfx/SKILL.md" > /dev/null
ln -s "$TMP/mine/skills/sfx" "$T/sfx"

run_setup --uninstall story sfx sound
check "refusing a named skill exits 1" [ "$code" -eq 1 ]
check "the refused folder is reported" says "$T/story was not installed by this script"
check "the refused folder is unchanged" [ "$(cat "$T/story/SKILL.md")" = mine ]
check "the user's own link is kept" [ -L "$T/sfx" ]
check "the other named skill is still removed" missing "$T/sound"

# Names that must never reach rm. The marker makes the outer folder look like a copy.
mkdir -p "$TMP/outside"
touch "$TMP/outside/.imagineart-setup-copy" "$T/.imagineart-setup-copy"
for bad in ../outside . .. "" my-skill nope; do
  run_setup --uninstall canvas "$bad"
  check "uninstall '$bad' exits 1" [ "$code" -eq 1 ]
  check "uninstall '$bad' removes nothing" [ -d "$TMP/outside" -a -d "$T/my-skill" -a -L "$T/canvas" ]
done
rm "$T/.imagineart-setup-copy"

# Skills that left the repo: a broken link, and a marked copy. Also a link into another clone.
ln -s "$REPO/skills/retired-a" "$T/retired-a"
ln -s "$REPO/skills/retired-b" "$T/retired-b"
mkdir "$T/retired-copy"
touch "$T/retired-copy/.imagineart-setup-copy"
mkdir -p "$TMP/clone/.claude-plugin" "$TMP/clone/skills/blender"
cp "$REPO/.claude-plugin/marketplace.json" "$TMP/clone/.claude-plugin/"
touch "$TMP/clone/skills/blender/SKILL.md"
rm "$T/blender"
ln -s "$TMP/clone/skills/blender" "$T/blender"
ln -s "$TMP/gone/skills/other" "$T/other"

run_setup --uninstall retired-a
check "a retired skill can be named" missing "$T/retired-a"
run_setup --uninstall
check "uninstall all exits 0" [ "$code" -eq 0 ]
check "uninstall all leaves only what setup did not make" installed "my-skill other sfx story "
check "uninstall all reports retired skills" says "retired-copy removed"
check "uninstall never follows a link" [ -f "$LINKED" -a -f "$TMP/clone/skills/blender/SKILL.md" ]

T="$TMP/none"
run_setup --uninstall
check "uninstall from a missing folder exits 0" [ "$code" -eq 0 ]
check "uninstall does not create the folder" missing "$T"

exit "$fail"

#!/usr/bin/env bash
# Run: bash tests/test.sh  (needs chezmoi; never touches your real home)
set -u
REPO=$(cd "$(dirname "$0")/.." && pwd)
FAILS=0
ROOT=$(mktemp -d); trap 'rm -rf "$ROOT"' EXIT

ok()   { printf 'ok   %s\n' "$1"; }
fail() { printf 'FAIL %s\n' "$1"; FAILS=$((FAILS+1)); }
check() { local name=$1; shift; if "$@" >/dev/null 2>&1; then ok "$name"; else fail "$name"; fi; }
new_home() { H=$(mktemp -d "$ROOT/home.XXXXXX"); }
run_apply() { # machine
  new_home
  env -u XDG_CONFIG_HOME -u XDG_DATA_HOME HOME="$H" chezmoi init --apply --exclude=externals \
    --source="$REPO" --promptString "Machine type=$1" >/dev/null
}

echo "== source tree"
run_apply arch
check "arch gets ghostty config" test -f "$H/.config/ghostty/config.ghostty"
check "arch gets bashrc" test -f "$H/.bashrc"
check "arch gets nvim config" test -f "$H/.config/nvim/init.lua"
check "arch has no symlinks" test -z "$(find "$H" -type l)"
check "arch home is not a repo" test ! -e "$H/.git"
ARCH=$H
run_apply ubuntu-dev
check "ubuntu-dev gets bashrc" test -f "$H/.bashrc"
check "ubuntu-dev gets nvim config" test -f "$H/.config/nvim/init.lua"
check "ubuntu-dev has no ghostty" test ! -e "$H/.config/ghostty"
check "ubuntu-dev has no gtk" test ! -e "$H/.config/gtk-3.0"
check "ubuntu-dev has no repo extras" test ! -e "$H/packages"
UB=$H

echo "== per-machine config"
check "arch has 45-arch.sh" test -f "$ARCH/.bashrc.d/45-arch.sh"
check "ubuntu-dev has no 45-arch.sh" test ! -e "$UB/.bashrc.d/45-arch.sh"
check "arch tmux copies with wl-copy" grep -q wl-copy "$ARCH/.config/tmux/machine.conf"
check "ubuntu-dev has no wl-copy" bash -c "! grep -rq wl-copy '$UB/.tmux.conf' '$UB/.config/tmux'"
check "git editor is nvim" bash -c "[ \"\$(git config -f '$UB/.config/git/config' core.editor)\" = nvim ]"
check "no dotfiles alias" bash -c "! grep -rq 'alias dotfiles' '$UB/.bashrc.d'"
STUB=$ROOT/stub; mkdir -p "$STUB"
printf '#!/bin/sh\nexit 0\n' > "$STUB/batcat"
printf '#!/bin/sh\necho "unknown option: $1" >&2; exit 2\n' > "$STUB/fzf"
chmod +x "$STUB"/*
check "cat uses batcat when bat is missing" bash -c "PATH='$STUB'; shopt -s expand_aliases; . '$UB/.bashrc.d/40-aliases.sh'; [[ \$(alias cat) == *batcat* ]]"
check "old fzf is silent" bash -c "out=\$(PATH='$STUB' '$BASH' -c \". '$UB/.bashrc.d/90-tools.sh'\" 2>&1); [ -z \"\$out\" ]"

echo; [ "$FAILS" -eq 0 ] && echo "all passed" || { echo "$FAILS failed"; exit 1; }

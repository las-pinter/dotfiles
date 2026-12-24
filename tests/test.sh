#!/usr/bin/env bash
# shellcheck disable=SC2015,SC2016  # stubs need literal $, and ok/fail never fails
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

echo "== install.sh"
# Local stand-ins for the tmux plugin repos, so the tests need no network
for n in tpm tmux; do
  git init -q "$ROOT/src-$n"
  git -C "$ROOT/src-$n" -c user.email=t@t -c user.name=t commit -q --allow-empty -m init
done
printf '[url "%s"]\n\tinsteadOf = https://github.com/tmux-plugins/tpm.git\n[url "%s"]\n\tinsteadOf = https://github.com/catppuccin/tmux.git\n' \
  "$ROOT/src-tpm" "$ROOT/src-tmux" > "$ROOT/gitconfig"
# Stubs record what would have been run
BIN=$ROOT/bin; LOG=$ROOT/calls.log; mkdir -p "$BIN"
for c in pacman yay apt-get flatpak mkinitcpio; do
  printf '#!/bin/sh\necho "%s $*" >> "%s"\n' "$c" "$LOG" > "$BIN/$c"
done
printf '#!/bin/sh\necho "sudo $*" >> "%s"\n[ "$1" = cp ] && exec "$@"\nexec "$@"\n' "$LOG" > "$BIN/sudo"
# curl: log the URL and write a fake archive of the right shape
cat > "$BIN/curl" <<CURL
#!/usr/bin/env bash
out= url=
while [ \$# -gt 0 ]; do case \$1 in -o) out=\$2; shift;; -w) shift;; http*) url=\$1;; esac; shift; done
echo "curl \$url" >> "$LOG"
case \$url in
  */lazygit/releases/latest) printf 'https://github.com/jesseduffield/lazygit/releases/tag/v9.9.9'; exit ;;
esac
d=\$(mktemp -d)
case \$url in
  *nvim-*) mkdir -p "\$d/nvim-linux-x86_64/bin"; printf '#!/bin/sh\necho NVIM v0.12.6\n' > "\$d/nvim-linux-x86_64/bin/nvim"; chmod +x "\$d/nvim-linux-x86_64/bin/nvim"; tar -czf "\$out" -C "\$d" nvim-linux-x86_64 ;;
  *starship-*) echo x > "\$d/starship"; tar -czf "\$out" -C "\$d" starship ;;
  *lazygit_*) echo x > "\$d/lazygit"; tar -czf "\$out" -C "\$d" lazygit ;;
  *tree-sitter-*) echo x | gzip > "\$out" ;;
esac
rm -rf "\$d"
CURL
chmod +x "$BIN"/*

inst() { # answer args...
  local a=$1; shift
  printf '%s\n' "$a" | env -u XDG_CONFIG_HOME -u XDG_DATA_HOME HOME="$H" GIT_CONFIG_GLOBAL="$ROOT/gitconfig" \
    ETC_DIR="${ETC:-$ROOT/no-etc}" PATH="$BIN:$PATH" bash "${SRC:-$REPO}/install.sh" "$@" > "$ROOT/out" 2>&1
}
snapshot() { (cd "$H" && find . -type f ! -name chezmoistate.boltdb -exec md5sum {} + | sort); }
backups() { find "$H" -maxdepth 1 -name '.dotfiles-backup-*' | wc -l; }

new_home; echo mine > "$H/.bashrc"
inst y arch; check "install succeeds" test $? -eq 0
check "existing bashrc is replaced" grep -q bashrc.d "$H/.bashrc"
check "old bashrc is backed up" bash -c "grep -qx mine '$H'/.dotfiles-backup-*/.bashrc"
check "tmux plugins fetched" test -d "$H/.tmux/plugins/tpm/.git"
check "no packages without --packages" test ! -e "$LOG"
before=$(snapshot); n=$(backups)
inst "" arch; check "second run succeeds without a prompt" bash -c "! grep -q 'Apply these' '$ROOT/out'"
check "second run changes nothing" test "$before" = "$(snapshot)"
check "second run makes no backup" test "$n" = "$(backups)"

new_home; echo mine > "$H/.bashrc"; before=$(snapshot)
inst n arch; check "answering no leaves home untouched" test "$before" = "$(snapshot)"
inst y arch --dry-run; check "dry run leaves home untouched" test "$before" = "$(snapshot)"
check "dry run shows the diff" grep -q bashrc "$ROOT/out"

new_home; inst y; check "missing machine exits 2" test $? -eq 2
inst y debian; check "unknown machine exits 2" test $? -eq 2
check "bad arguments change nothing" test -z "$(ls -A "$H")"

new_home; SRC="$ROOT/with space/repo"; mkdir -p "$SRC"; cp -R "$REPO/." "$SRC"
inst y ubuntu-dev; check "clone path with spaces works" test -f "$H/.bashrc"
check "chezmoi remembers that path" bash -c "[ \"\$(HOME='$H' chezmoi source-path)\" = '$SRC/home' ]"
unset SRC
new_home; inst y arch; inst y ubuntu-dev
check "switching type succeeds" test -f "$H/.bashrc"
check "new machine type is stored" bash -c "HOME='$H' chezmoi execute-template '{{ .machine }}' | grep -qx ubuntu-dev"

echo "== packages"
check "no package in both pacman and aur" bash -c "[ -z \"\$(comm -12 <(sort '$REPO/packages/arch/pacman.txt') <(sort '$REPO/packages/arch/aur.txt'))\" ]"
check "chezmoi is in pacman list" grep -qx chezmoi "$REPO/packages/arch/pacman.txt"
new_home; rm -f "$LOG"; inst y arch --packages
check "arch installs pacman list as arguments" grep -q '^pacman -Syu --needed .*base-devel' "$LOG"
check "arch installs aur list" grep -q '^yay -S --needed .*brave-bin' "$LOG"
check "arch installs flatpaks" grep -q '^flatpak install .*com.bambulab.BambuStudio' "$LOG"
new_home; rm -f "$LOG"; inst y ubuntu-dev --packages
check "ubuntu installs apt list" grep -q '^apt-get install -y .*git-delta' "$LOG"
check "ubuntu runs no pacman" bash -c "! grep -q pacman '$LOG'"
check "nvim is installed" test -x "$H/.local/bin/nvim"
check "starship is installed" test -x "$H/.local/bin/starship"
check "lazygit is installed" test -x "$H/.local/bin/lazygit"
check "tree-sitter is installed" test -x "$H/.local/bin/tree-sitter"
check "lazygit url carries the version" grep -q 'v9.9.9/lazygit_9.9.9_linux_x86_64' "$LOG"
new_home; rm -f "$LOG"; inst y ubuntu-dev --packages --dry-run
check "dry run installs nothing" bash -c "[ ! -e '$LOG' ] && [ -z \"\$(ls -A '$H')\" ]"

echo "== system"
new_etc() { ETC=$(mktemp -d "$ROOT/etc.XXXXXX"); mkdir "$ETC/default"; echo old > "$ETC/pacman.conf"; echo old > "$ETC/mkinitcpio.conf"; echo 'GRUB_CMDLINE_LINUX_DEFAULT=""' > "$ETC/default/grub"; }
new_etc; new_home; inst y arch                         # config first, so only /etc asks below
rm -f "$LOG"; inst n arch --system
check "no leaves etc alone" grep -qx old "$ETC/pacman.conf"
inst y arch --system
check "yes copies pacman.conf" cmp -s "$ETC/pacman.conf" "$REPO/system/arch/etc/pacman.conf"
check "old etc file is kept" bash -c "grep -qx old '$ETC'/pacman.conf.bak-*"
check "initramfs rebuilt" grep -q '^mkinitcpio -P' "$LOG"
check "grub warning shown" grep -q 'nvidia_drm.modeset=1' "$ROOT/out"
rm -f "$LOG"; inst "" arch --system
check "identical etc: no prompt" bash -c "! grep -q 'Copy these' '$ROOT/out'"
check "identical etc: no rebuild" test ! -e "$LOG"
echo old > "$ETC/pacman.conf"; inst y arch --system
check "rebuild only when mkinitcpio changed" bash -c "! grep -q mkinitcpio '$LOG'"
inst y ubuntu-dev --system; check "system on ubuntu-dev exits 2" test $? -eq 2
unset ETC

echo "== review fixes"
# Plugin folders chezmoi cannot pull: move them aside instead of failing
new_home; mkdir -p "$H/.tmux/plugins/tpm"; echo mine > "$H/.tmux/plugins/tpm/note"
git clone -q "$ROOT/src-tmux" "$H/.tmux/plugins/tmux"
git -C "$H/.tmux/plugins/tmux" remote set-url origin https://github.com/catppuccin/tmux.git
git -C "$H/.tmux/plugins/tmux" checkout -q --detach
inst y arch; check "install works with unpullable plugin folders" test $? -eq 0
check "non-git plugin folder is kept in backup" bash -c "grep -qx mine '$H'/.dotfiles-backup-*/.tmux/plugins/tpm/note"
check "detached plugin folder is replaced" git -C "$H/.tmux/plugins/tmux" symbolic-ref -q HEAD
check "plain apply works afterwards" env HOME="$H" GIT_CONFIG_GLOBAL="$ROOT/gitconfig" chezmoi apply --force
new_home; mkdir -p "$H/.tmux/plugins/tpm"; echo mine > "$H/.tmux/plugins/tpm/note"
inst n arch; check "no keeps the plugin folder" grep -qx mine "$H/.tmux/plugins/tpm/note"

# eza is not installed on a fresh machine
new_home; inst y ubuntu-dev
check "ls is not aliased without eza" bash -c "PATH='$STUB'; shopt -s expand_aliases; . '$H/.bashrc.d/40-aliases.sh'; ! alias ls"

# a failed package step must not lose the initramfs rebuild
new_etc; new_home; rm -f "$LOG"; mv "$BIN/pacman" "$ROOT/pacman.ok"
printf '#!/bin/sh\nexit 1\n' > "$BIN/pacman"; chmod +x "$BIN/pacman"
inst y arch --system --packages; check "failed packages stop the run" test $? -ne 0
mv "$ROOT/pacman.ok" "$BIN/pacman"
inst y arch --system
check "initramfs is rebuilt on the next run" grep -q '^mkinitcpio -P' "$LOG"
rm -f "$LOG"; inst y arch --system
check "and only once" bash -c "! grep -qs mkinitcpio '$LOG'"
unset ETC

# things replaced by a file or folder are backed up too
new_home; mkdir "$H/.bash_aliases"; echo keep > "$H/.bash_aliases/f"
inst y arch
check "folder in the way of a file is backed up" bash -c "grep -qx keep '$H'/.dotfiles-backup-*/.bash_aliases/f"
new_home; mkdir "$H/real-config"; echo other > "$H/real-config/other"; ln -s real-config "$H/.config"
inst y arch; check "symlinked .config installs" test $? -eq 0
check "replaced symlink is recorded" bash -c "grep -q '.config -> real-config' '$H'/.dotfiles-backup-*/symlinks.txt"
check "files behind the symlink survive" grep -qx other "$H/real-config/other"

check "sync recipe stages new files" grep -q 'chezmoi git -- add -A' "$REPO/README.md"

echo "== real-machine dry run"
new_home; printf '\n' > "$H/.bash_aliases"; mkdir -p "$H/.config/gtk-3.0" "$H/.config/gtk-4.0"
for v in 3 4; do cp "$REPO"/home/dot_config/gtk-$v.0/*settings.ini "$H/.config/gtk-$v.0/settings.ini"; chmod 600 "$H/.config/gtk-$v.0/settings.ini"; done
inst y arch --dry-run
check "blank .bash_aliases is not deleted" bash -c "! grep -q 'a/.bash_aliases' '$ROOT/out'"
check "gtk files keep mode 600" bash -c "! grep -q '^old mode' '$ROOT/out'"
check "preview has no template warning" bash -c "! grep -q 'config file template has changed' '$ROOT/out'"
check "dry run still writes nothing" test ! -e "$H/.config/chezmoi"

echo "== save-packages.sh"
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
PK=$ROOT/pk; PB=$ROOT/pkbin; mkdir -p "$PK/packages/arch" "$PB"
cp "$REPO/save-packages.sh" "$PK/" 2>/dev/null
printf 'git\ngone\n' > "$PK/packages/arch/pacman.txt"; echo yay > "$PK/packages/arch/aur.txt"; echo org.old.App > "$PK/packages/arch/flatpak.txt"
git init -q "$PK"; git -C "$PK" add -A; git -C "$PK" commit -qm init
git init -q --bare "$ROOT/pk.git"; git -C "$PK" remote add origin "$ROOT/pk.git"; git -C "$PK" push -qu origin HEAD
printf '#!/bin/sh\ncase $1 in -Qqen) printf "zsh\\ngit\\n";; -Qqem) printf "yay\\nyay-debug\\nbrave-bin\\n";; esac\n' > "$PB/pacman"
printf '#!/bin/sh\necho org.new.App\n' > "$PB/flatpak"; chmod +x "$PB"/*
save() { PATH="$PB:$PATH" bash "$PK/save-packages.sh" "$@" > "$ROOT/out" 2>&1; }
list_is() { [ "$(tr '\n' ' ' < "$PK/packages/arch/$1.txt")" = "$2 " ]; }
save --dry-run
check "dry run shows additions and removals" bash -c "grep -q '+ zsh' '$ROOT/out' && grep -q -- '- gone' '$ROOT/out'"
check "dry run changes no list" list_is pacman "git gone"
echo unrelated > "$PK/other"; git -C "$PK" add other
save; check "save succeeds" test $? -eq 0
check "pacman list mirrors the machine" list_is pacman "git zsh"
check "aur list skips debug packages" list_is aur "brave-bin yay"
check "flatpak list updated" list_is flatpak "org.new.App"
check "change is pushed" test "$(git -C "$PK" rev-parse HEAD)" = "$(git -C "$ROOT/pk.git" rev-parse HEAD)"
check "only the lists are committed" bash -c "! git -C '$PK' show --name-only --format= HEAD | grep -qx other"
head=$(git -C "$PK" rev-parse HEAD); save
check "second run makes no commit" test "$head" = "$(git -C "$PK" rev-parse HEAD)"
printf '#!/bin/sh\nexit 1\n' > "$PB/pacman"; save
check "a failing pacman does not empty the lists" list_is pacman "git zsh"

echo; [ "$FAILS" -eq 0 ] && echo "all passed" || { echo "$FAILS failed"; exit 1; }

#!/usr/bin/env bash
# Set up this machine from the repo. See README.md.
set -euo pipefail

REPO_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
ETC_DIR=${ETC_DIR:-/etc}
STAMP=$(date +%Y%m%d-%H%M%S)
MACHINE='' PACKAGES=0 SYSTEM=0 DRY_RUN=0
BACKUP=$HOME/.dotfiles-backup-$STAMP
# Stays on disk until the rebuild succeeds, so a failed run cannot lose it
PENDING=$HOME/.local/state/dotfiles/initramfs-pending
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

usage() {
    echo "usage: ./install.sh <arch|ubuntu-dev> [--packages] [--system] [--dry-run]" >&2
    exit 2
}
say()     { printf '=== %s\n' "$*"; }
confirm() { local reply=''; read -rp "$1 [y/N] " reply || true; [[ $reply == [yY]* ]]; }
run()     { if ((DRY_RUN)); then echo "would run: $*"; else "$@"; fi; }
list()    { grep -vE '^\s*(#|$)' "$1"; }

parse_args() {
    local arg
    for arg in "$@"; do
        case $arg in
            arch | ubuntu-dev) [[ -z $MACHINE ]] || usage; MACHINE=$arg ;;
            --packages) PACKAGES=1 ;;
            --system) SYSTEM=1 ;;
            --dry-run) DRY_RUN=1 ;;
            *) usage ;;
        esac
    done
    [[ -n $MACHINE ]] || usage
    if ((SYSTEM)) && [[ $MACHINE != arch ]]; then
        echo "--system is only for arch" >&2
        exit 2
    fi
}

# --- /etc ------------------------------------------------------------------
apply_system() {
    say "/etc configuration"
    local src dst changed=()
    for src in "$REPO_DIR"/system/arch/etc/*; do
        dst=$ETC_DIR/${src##*/}
        cmp -s "$src" "$dst" && continue
        changed+=("$src")
        diff -u "$dst" "$src" || true
    done
    if ((${#changed[@]} == 0)); then
        echo "Already up to date."
    elif ((DRY_RUN)); then
        echo "would copy: ${changed[*]##*/}"
    elif confirm "Copy these files to $ETC_DIR?"; then
        for src in "${changed[@]}"; do
            dst=$ETC_DIR/${src##*/}
            [[ ! -e $dst ]] || sudo cp -p "$dst" "$dst.bak-$STAMP"
            sudo cp "$src" "$dst"
            if [[ ${src##*/} == mkinitcpio.conf ]]; then
                mkdir -p "${PENDING%/*}" && : > "$PENDING"
            fi
        done
    else
        echo "Left $ETC_DIR unchanged."
    fi
    # Bootloader settings are only checked, never edited
    if [[ -f $ETC_DIR/default/grub ]] && ! grep -q 'nvidia_drm.modeset=1' "$ETC_DIR/default/grub"; then
        echo "WARNING: nvidia_drm.modeset=1 is missing from $ETC_DIR/default/grub."
        echo "Add it to GRUB_CMDLINE_LINUX_DEFAULT, then: sudo grub-mkconfig -o /boot/grub/grub.cfg"
    fi
}

# --- packages --------------------------------------------------------------
install_arch_packages() {
    local dir=$REPO_DIR/packages/arch pkgs
    # Names go in as arguments: feeding them on stdin would also answer pacman's prompts
    mapfile -t pkgs < <(list "$dir/pacman.txt")
    run sudo pacman -Syu --needed "${pkgs[@]}"

    if ! command -v yay >/dev/null; then
        run git clone https://aur.archlinux.org/yay.git "$TMP/yay"
        if ((!DRY_RUN)); then (cd "$TMP/yay" && makepkg -si); fi
    fi
    mapfile -t pkgs < <(list "$dir/aur.txt")
    run yay -S --needed "${pkgs[@]}"

    mapfile -t pkgs < <(list "$dir/flatpak.txt")
    run flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo
    run flatpak install -y flathub "${pkgs[@]}"
}

# Download the latest official release of a tool that apt lacks or has too old
fetch() { curl -fsSL -o "$2" "$1"; }

install_releases() {
    local bin=$HOME/.local/bin opt=$HOME/.local/opt
    local gh=https://github.com cpu nvim_cpu ts_cpu ver
    case $(uname -m) in
        x86_64) cpu=x86_64 nvim_cpu=x86_64 ts_cpu=x64 ;;
        aarch64) cpu=aarch64 nvim_cpu=arm64 ts_cpu=arm64 ;;
        *) echo "No release downloads for $(uname -m)" >&2; return 1 ;;
    esac
    mkdir -p "$bin" "$opt"

    ver=$(PATH="$bin:$PATH" nvim --version 2>/dev/null | sed -n '1s/^NVIM v//p') || ver=''
    if [[ -z $ver || $(printf '%s\n' 0.12 "$ver" | sort -V | head -n1) != 0.12 ]]; then
        say "Neovim"
        fetch "$gh/neovim/neovim/releases/latest/download/nvim-linux-$nvim_cpu.tar.gz" "$TMP/nvim.tar.gz"
        rm -rf "$opt/nvim-linux-$nvim_cpu"
        tar -xzf "$TMP/nvim.tar.gz" -C "$opt"
        ln -sfn "$opt/nvim-linux-$nvim_cpu/bin/nvim" "$bin/nvim"
    fi
    if ! PATH="$bin:$PATH" command -v starship >/dev/null; then
        say "Starship"
        fetch "$gh/starship/starship/releases/latest/download/starship-$cpu-unknown-linux-musl.tar.gz" "$TMP/starship.tar.gz"
        tar -xzf "$TMP/starship.tar.gz" -C "$bin" starship
    fi
    if ! PATH="$bin:$PATH" command -v lazygit >/dev/null; then
        say "lazygit"
        # The file name contains the version, so look up the latest tag first
        ver=$(curl -fsSLI -o /dev/null -w '%{url_effective}' "$gh/jesseduffield/lazygit/releases/latest")
        ver=${ver##*/v}
        fetch "$gh/jesseduffield/lazygit/releases/download/v$ver/lazygit_${ver}_linux_${nvim_cpu}.tar.gz" "$TMP/lazygit.tar.gz"
        tar -xzf "$TMP/lazygit.tar.gz" -C "$bin" lazygit
    fi
    if ! PATH="$bin:$PATH" command -v tree-sitter >/dev/null; then
        say "tree-sitter CLI"
        fetch "$gh/tree-sitter/tree-sitter/releases/latest/download/tree-sitter-linux-$ts_cpu.gz" "$TMP/tree-sitter.gz"
        gunzip -c "$TMP/tree-sitter.gz" > "$bin/tree-sitter"
    fi
    chmod +x "$bin"/{starship,lazygit,tree-sitter} 2>/dev/null || true
}

install_packages() {
    say "Packages"
    if [[ $MACHINE == arch ]]; then
        install_arch_packages
    else
        local pkgs
        mapfile -t pkgs < <(list "$REPO_DIR/packages/ubuntu-dev/apt.txt")
        run sudo apt-get update
        run sudo apt-get install -y "${pkgs[@]}"
        if ((DRY_RUN)); then
            echo "would download if missing: nvim, starship, lazygit, tree-sitter"
        else
            install_releases
        fi
    fi
}

# --- config ----------------------------------------------------------------
ensure_chezmoi() {
    command -v chezmoi >/dev/null && return 0
    if ((DRY_RUN)); then
        echo "chezmoi is not installed, so there is no config diff to show."
        return 1
    fi
    say "Installing chezmoi"
    if [[ $MACHINE == arch ]]; then
        sudo pacman -S --needed chezmoi
    else
        sh -c "$(curl -fsSL https://get.chezmoi.io)" -- -b "$HOME/.local/bin"
        export PATH="$HOME/.local/bin:$PATH"
    fi
}

# Keep a copy of everything apply is about to overwrite, replace or remove
backup_changed() {
    local line path target dirs
    dirs=$("${preview[@]}" managed --include=dirs)
    while IFS= read -r line; do
        [[ -n $line ]] || continue
        path=${line:3}
        target=$HOME/$path
        if [[ -L $target ]]; then
            # Note where it pointed. The files behind a folder link stay where they are
            mkdir -p "$BACKUP"
            echo "$path -> $(readlink "$target")" >> "$BACKUP/symlinks.txt"
        fi
        if [[ -f $target ]]; then
            mkdir -p "$BACKUP/$(dirname "$path")"
            cp -p "$target" "$BACKUP/$path"
        elif [[ -d $target && ! -L $target ]] && ! grep -qxF -- "$path" <<< "$dirs"; then
            mkdir -p "$BACKUP/$(dirname "$path")"
            cp -a "$target" "$BACKUP/$path"
        fi
    done <<< "$1"
}

# chezmoi runs "git pull" in existing plugin folders, which fails unless each
# one is a clone of the same repo, on a branch, with no commits of its own
unpullable_plugins() {
    local entry dir want have
    for entry in tpm=tmux-plugins/tpm tmux=catppuccin/tmux; do
        dir=$HOME/.tmux/plugins/${entry%%=*}
        want=${entry#*=}
        [[ -e $dir ]] || continue
        have=$(git -C "$dir" config remote.origin.url 2>/dev/null) || have=''
        have=${have%/}
        have=${have%.git}
        if [[ -d $dir/.git && $have == *github.com[:/]"$want" ]] &&
            git -C "$dir" symbolic-ref -q HEAD >/dev/null &&
            [[ $(git -C "$dir" rev-list --count '@{upstream}..HEAD' 2>/dev/null) == 0 ]]; then
            continue
        fi
        echo ".tmux/plugins/${entry%%=*}"
    done
}

apply_config() {
    say "Config"
    ensure_chezmoi || return 0
    # Preview with a throwaway chezmoi config, so that "no" leaves no trace
    local q=${REPO_DIR//\\/\\\\}
    q=${q//\"/\\\"}
    printf 'sourceDir = "%s"\n[data]\nmachine = "%s"\n' "$q" "$MACHINE" > "$TMP/chezmoi.toml"
    local preview=(chezmoi --config "$TMP/chezmoi.toml" --persistent-state "$TMP/state.boltdb")
    local status
    status=$("${preview[@]}" status --exclude=externals)

    local plugins
    plugins=$(unpullable_plugins)

    if [[ -n $status$plugins ]]; then
        "${preview[@]}" diff --exclude=externals --no-pager
        if [[ -n $plugins ]]; then
            echo "These plugin folders cannot be updated; they will be moved to $BACKUP and cloned again:"
            echo "$plugins"
        fi
        ((DRY_RUN)) && return 0
        confirm "Apply these changes to $HOME?" || { echo "Nothing changed."; exit 1; }
        backup_changed "$status"
        local path
        while IFS= read -r path; do
            [[ -n $path ]] || continue
            mkdir -p "$BACKUP/$(dirname "$path")"
            mv "$HOME/$path" "$BACKUP/$path"
        done <<< "$plugins"
        [[ ! -d $BACKUP ]] || echo "Old files saved in $BACKUP"
    else
        echo "Config files already match."
        ((DRY_RUN)) && return 0
    fi
    chezmoi init --prompt --source="$REPO_DIR" --promptString "Machine type=$MACHINE"
    chezmoi apply --force
}

main() {
    parse_args "$@"
    # /etc first: a new pacman.conf (multilib) must be in place before packages
    if ((SYSTEM)); then apply_system; fi
    if ((PACKAGES)); then install_packages; fi
    if ((SYSTEM)) && [[ -e $PENDING ]]; then
        run sudo mkinitcpio -P
        run rm -f "$PENDING"
    fi
    apply_config
}

main "$@"

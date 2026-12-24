# chezmoi Restructure Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Turn the bare-repo dotfiles into a chezmoi repo with `./install.sh <arch|ubuntu-dev>`.

**Architecture:** `home/` is the chezmoi source, with the machine type in `.machine`. Packages and `/etc` are handled by `install.sh`, outside `chezmoi apply`.

**Tech Stack:** bash, chezmoi, shellcheck.

**Spec:** `docs/superpowers/specs/2026-12-24-dotfiles-restructure-design.md`

## Global Constraints
- Work on branch `restructure`; `main` is not changed.
- No symlinks from `$HOME` into the repo; `chezmoi apply` never uses `sudo`.
- Machine types are exactly `arch` and `ubuntu-dev`.
- Backups go to `~/.dotfiles-backup-<timestamp>/`.
- Neovim 0.12 or newer on `ubuntu-dev`.
- Tests run with a temporary `HOME` and stubbed `sudo`, `pacman`, `yay`, `apt-get`, `flatpak`.

## Review Focus
1. A home folder with differing existing files: each is backed up before being overwritten.
2. Answering "no" at the prompt: nothing in `$HOME` or `/etc` changes.
3. A clone path containing spaces: install still works.
4. A second run: no prompt, no new backup folder.
5. A missing or unknown machine type: usage message, exit 2, nothing changes.

---

### Task 1: chezmoi source tree
**Files:** Create `.chezmoiroot`, `home/.chezmoi.toml.tmpl`, `home/.chezmoiignore`, `home/.chezmoiexternal.toml`, `tests/test.sh`. Move config files into `home/` with `dot_` names.

**Produces:** data key `.machine`; `tests/test.sh` with `run_apply <machine>`.

- [ ] Write tests: `arch` gets `.config/ghostty/config.ghostty`; `ubuntu-dev` gets neither it nor `.config/gtk-3.0`; both get `.bashrc` and `.config/nvim/init.lua`; no symlinks under `$HOME`. Run `bash tests/test.sh`: FAIL.
- [ ] `git mv` the files. Template: `machine = promptStringOnce . "machine" "Machine type"`, `sourceDir = .chezmoi.workingTree`. Ignore Arch-only files unless `.machine` is `arch`. Externals (git-repo): `tmux-plugins/tpm` to `.tmux/plugins/tpm`, `catppuccin/tmux` to `.tmux/plugins/tmux`.
- [ ] Delete `alacritty.toml`. Run tests: PASS. Commit.

### Task 2: Per-machine config
**Files:** Modify `home/dot_bashrc.d/{30-env,40-aliases,90-tools}.sh`, `home/dot_tmux.conf`, `home/dot_config/git/config`. Create `home/dot_bashrc.d/45-arch.sh`, `home/dot_config/tmux/machine.conf.tmpl`.

- [ ] Tests: `ubuntu-dev` has no `45-arch.sh` and no `wl-copy`; with only `batcat` on `PATH`, `cat` aliases to `batcat`; with an `fzf` rejecting `--bash`, sourcing `90-tools.sh` prints nothing; git editor is `nvim`. FAIL.
- [ ] Move the Arch alias block to `45-arch.sh`; remove the `dotfiles` alias; `source-file -q ~/.config/tmux/machine.conf` before TPM; `MANPAGER` uses the same bat command.
- [ ] Run tests: PASS. Commit.

### Task 3: install.sh, config apply
**Files:** Create `install.sh`.

**Produces:** `install.sh <machine> [--packages] [--system] [--dry-run]`; functions `ensure_chezmoi()`, `backup_changed()`, `apply_config()`; variables `MACHINE`, `REPO_DIR`, `DRY_RUN`.

- [ ] Tests: the five Review Focus cases; `--dry-run` leaves `$HOME` unchanged. FAIL.
- [ ] Implement: `chezmoi init --source="$REPO_DIR" --promptString "Machine type=$MACHINE"`, then diff, confirm, back up files listed by `chezmoi status`, apply. `ensure_chezmoi` uses `pacman` on `arch`, `get.chezmoi.io` into `~/.local/bin` on `ubuntu-dev`.
- [ ] Run tests and `shellcheck install.sh tests/test.sh`: PASS. Commit.

### Task 4: --packages
**Files:** Create `packages/arch/{pacman,aur,flatpak}.txt`, `packages/ubuntu-dev/apt.txt`. Modify `install.sh`.

**Produces:** `install_packages()`, run before `apply_config`.

- [ ] Tests: no name is in both `pacman.txt` and `aur.txt` (the current list mixes them, so `pacman -S` would fail); `chezmoi` is in `pacman.txt`; stubs record the expected commands per machine; dry run calls none. FAIL.
- [ ] `apt.txt`: `bash-completion bat build-essential curl eza fd-find fzf git git-delta less man-db openssh-client ripgrep tmux unzip zoxide`. On `ubuntu-dev`, fetch Neovim, Starship, lazygit and tree-sitter CLI from official releases into `~/.local` when missing or too old. On `arch`, bootstrap `yay` if missing.
- [ ] Run tests: PASS. Commit.

### Task 5: --system
**Files:** `git mv etc-backup/* system/arch/etc/`. Modify `install.sh`.

**Produces:** `apply_system()`, with target root overridable by `ETC_DIR` for tests.

- [ ] Tests: identical files mean no prompt; "no" changes nothing; "yes" copies and keeps the old file as `<name>.bak-<timestamp>`; `mkinitcpio -P` runs only when that file changed; `ubuntu-dev --system` exits 2. FAIL.
- [ ] Implement. Keep the warn-only `nvidia_drm.modeset=1` GRUB check from `restore.sh`.
- [ ] Run tests: PASS. Commit.

### Task 6: Cleanup and README
**Files:** Delete `restore.sh`, `packages/pacman-explicit.txt`, `packages/pacman-aur.txt`, `packages/flatpak-apps.txt`. Create `README.md`.

- [ ] README: install, daily use, the sync order from the spec, moving the current machine over (start with `--dry-run`).
- [ ] Run `bash tests/test.sh` and `shellcheck`: PASS. Commit.

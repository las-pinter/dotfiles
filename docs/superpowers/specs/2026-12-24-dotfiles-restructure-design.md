# Dotfiles restructure: design

## Intent
Turn the home-folder bare repo into a regular, modular dotfiles repo that is fully separate from `$HOME`: no work tree there and no symlinks into the repo.

**Goals:** `arch` (desktop) and `ubuntu-dev` supported now; adding `arch-dev` later needs no rework; safe to re-run.

**Non-goals:** building `arch-dev` now, secrets management, editing GRUB or other bootloader settings.

## Approaches

| Approach | Good | Bad |
|---|---|---|
| **chezmoi (chosen)** | Home holds ordinary files; `diff` before applying; per-machine templates | New naming scheme; live edits need `re-add` |
| GNU Stow | Simple, folders per machine | Symlinks tie home to the repo |
| Own copy script | No dependency | Diff and sync-back logic to build and maintain |

## Layout

```
install.sh                 bootstrap: ./install.sh <arch|ubuntu-dev>
.chezmoiroot               contains "home"
home/                      chezmoi source
  .chezmoi.toml.tmpl       stores the machine type
  .chezmoiignore           skips files by machine type
  .chezmoiexternal.toml    TPM, Catppuccin for tmux
  dot_bashrc
  dot_bashrc.d/
  dot_config/
packages/arch/             pacman.txt  aur.txt  flatpak.txt
packages/ubuntu-dev/          apt.txt
system/arch/etc/           pacman.conf  mkinitcpio.conf
```

The `arch/` and `ubuntu/` config folders are gone: chezmoi uses one source tree, and the machine type decides what applies.

## Commands

`./install.sh <arch|ubuntu-dev> [--packages] [--system] [--dry-run]`

| Invocation | Effect |
|---|---|
| no flags | Installs chezmoi if missing, shows the diff, asks, applies (also fetches TPM and Catppuccin) |
| `--packages` | Also installs packages |
| `--system` | Arch only: shows the `/etc` diff, asks, copies; rebuilds initramfs if `mkinitcpio.conf` changed |
| `--dry-run` | Prints what would happen, changes nothing |

## Daily use

| Task | Command |
|---|---|
| Save a live edit to the repo | `chezmoi re-add` |
| Edit a templated file | `chezmoi edit <file>` |
| Start tracking a file | `chezmoi add <file>` |
| Preview, then apply repo changes | `chezmoi diff`, `chezmoi apply` |

Commit and push are done in the repo with plain Git.

## Syncing between machines
On the machine where you changed something, in this order:

1. `chezmoi re-add` (templated files: `chezmoi edit`)
2. Commit in the repo
3. `chezmoi update` (pulls with rebase, then applies)
4. Push

On the other machine, run `chezmoi update`; if it has its own unsaved edits, do steps 1 and 2 first. Don't run `re-add` between a plain `git pull` and `apply`: it would put the old local files back into the repo.

## Rules
- `chezmoi apply` never uses `sudo`. Packages and `/etc` run only through the flags.
- The repo can be cloned anywhere; the chezmoi config records where.
- Before the first apply, files that would change are copied to `~/.dotfiles-backup-<timestamp>/`.
- Use templates only where machines differ inside one file, since `re-add` skips templates.
- Machine-specific, untracked settings go in `~/.gitconfig.local`.

## Changes to existing config
- Arch aliases move to their own file, applied on Arch only.
- `wl-copy` moves out of the shared `.tmux.conf` into an Arch-only tmux file.
- `bat` aliases work with Ubuntu's `batcat`.
- `fzf --bash` is skipped quietly when the installed fzf is too old.
- Git editor becomes `nvim` without the `/usr/bin` path.
- `alacritty.toml`, `restore.sh`, `etc-backup/` and the `dotfiles` alias are removed from the repo. Files already on your machine are not deleted.

## ubuntu-dev
- Assumed to be a command-line machine: no Ghostty or GTK config.
- The Neovim config uses `vim.pack`, which needs Neovim 0.12. With `--packages`, Neovim, and also Starship and lazygit, come from their official releases into `~/.local` when apt has none or an old one.

## Later: arch-dev
Add `arch-dev` as a third machine type, with its own package list and ignore rules.

## Delivery and checks
- Work happens on a `restructure` branch; `main` stays as it is until you merge.
- Checks: `shellcheck`, then dry run, apply and re-run against a temporary home folder for the `arch` and `ubuntu-dev` types.
- `--packages` and `--system` can't be fully tested without your machines; that is stated at handover.

## Left to the builder
Script function layout, output wording, README text.

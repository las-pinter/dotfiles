# dotfiles

Managed with [chezmoi](https://chezmoi.io). `$HOME` gets ordinary files, not symlinks.

## Install

```bash
git clone https://github.com/las-pinter/dotfiles ~/dotfiles
cd ~/dotfiles
./install.sh arch --dry-run      # look first
./install.sh arch                # on a fresh Ubuntu VM: ./install.sh ubuntu-dev --packages
```

| Flag | Effect |
|---|---|
| (none) | Shows the diff, asks, applies the config |
| `--packages` | Also installs packages (on Arch this is a full `pacman -Syu`) |
| `--system` | Arch: copies `pacman.conf` and `mkinitcpio.conf` to `/etc` after asking |
| `--dry-run` | Changes nothing |

For a fresh Arch machine: `./install.sh arch --system --packages`.
Files that get overwritten are saved in `~/.dotfiles-backup-<timestamp>/`.

After the first install of the tmux config, press `prefix + I` inside tmux to install its plugins.

## Daily use

| Task | Command |
|---|---|
| Save a live edit | `chezmoi re-add` |
| Edit a templated file | `chezmoi edit <file>` |
| Track a new file | `chezmoi add <file>` |
| Preview, apply | `chezmoi diff`, `chezmoi apply` |

## Package lists (Arch)

```bash
./save-packages.sh --dry-run    # what would change
./save-packages.sh              # update the lists, commit, push
```

The lists mirror the machine: uninstalled packages are removed from them.
The `ubuntu-dev` list is kept short by hand.

## Syncing machines

On the machine where you changed something:

```bash
chezmoi re-add
chezmoi git -- add -A
chezmoi git -- commit -m "what changed"
chezmoi update          # pull with rebase, then apply
chezmoi git push
```

On the other machine: `chezmoi update`. If it has unsaved edits of its own, run `re-add`, `add -A` and `commit` first.
Do not run `re-add` between a plain `git pull` and `apply`: it puts the old local files back into the repo.

## Where things go

| Path | Content |
|---|---|
| `home/` | Config, in chezmoi naming (`dot_bashrc` is `~/.bashrc`) |
| `home/.chezmoiignore` | Which files a machine type skips |
| `packages/<machine>/` | Package lists |
| `system/arch/etc/` | Files for `/etc` |

Machine-only Git settings go in `~/.gitconfig.local`, which is not tracked.

## Tests

`bash tests/test.sh` uses a temporary home and stubbed package managers.

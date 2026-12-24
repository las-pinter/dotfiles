#!/usr/bin/env bash
# Write what is installed on this Arch machine into packages/arch, commit and push.
#   ./save-packages.sh [--dry-run]
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
DRY_RUN=0
case ${1:-} in
    '') ;;
    --dry-run) DRY_RUN=1 ;;
    *) echo "usage: ./save-packages.sh [--dry-run]" >&2; exit 2 ;;
esac
command -v pacman >/dev/null || { echo "This is for Arch: pacman not found." >&2; exit 1; }

changed=()
# update <list name> <command that prints the installed names>
update() {
    local file=packages/arch/$1.txt new old
    shift
    new=$("$@" 2>/dev/null | grep -v -- '-debug$' | LC_ALL=C sort -u) || new=''
    # Nothing back more likely means the command failed than that all is gone
    if [[ -z $new ]]; then
        echo "$file: got no packages, left as it is"
        return
    fi
    old=$(LC_ALL=C sort -u "$file")
    [[ $new != "$old" ]] || return 0
    echo "$file:"
    LC_ALL=C comm -13 <(echo "$old") <(echo "$new") | sed 's/^/  + /'
    LC_ALL=C comm -23 <(echo "$old") <(echo "$new") | sed 's/^/  - /'
    changed+=("$file")
    ((DRY_RUN)) || echo "$new" > "$file"
}

update pacman pacman -Qqen # installed on purpose, from the repos
update aur pacman -Qqem    # installed on purpose, from elsewhere
if command -v flatpak >/dev/null; then
    update flatpak flatpak list --app --columns=application
fi

if ((${#changed[@]} == 0)); then
    echo "Package lists are up to date."
elif ((!DRY_RUN)); then
    git commit -qm "arch: update package lists" -- "${changed[@]}"
    if git push -q; then
        echo "Committed and pushed."
    else
        echo "Committed, but not pushed. Run: chezmoi update && chezmoi git push" >&2
        exit 1
    fi
fi

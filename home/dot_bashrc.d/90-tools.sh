# fzf older than 0.48 has no --bash
fzf --bash >/dev/null 2>&1 && eval "$(fzf --bash)"
command -v zoxide  >/dev/null && eval "$(zoxide init bash)"
command -v starship >/dev/null && eval "$(starship init bash)"

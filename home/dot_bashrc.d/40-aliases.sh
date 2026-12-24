# Aliases
if command -v eza >/dev/null; then
  alias ls='eza --icons --group-directories-first'
  alias ll='eza -lah --icons --git --group-directories-first'
  alias lt='eza --tree --level=2 --icons'
fi
# Debian and Ubuntu install bat as batcat
if command -v bat >/dev/null; then
  alias cat='bat --paging=never'
elif command -v batcat >/dev/null; then
  alias bat='batcat'
  alias cat='batcat --paging=never'
fi
alias grep='grep --color=auto'
alias df='df -hT'
alias free='free -h'
alias ip='ip -c'
alias diff='diff --color=auto'

# Git
alias gistat='git status'
alias gipure='git pull --rebase'
alias gilonast='git log --name-status'
alias gicoam='git commit --amend'
alias gibra='git branch -a'
alias gichema='git checkout main'

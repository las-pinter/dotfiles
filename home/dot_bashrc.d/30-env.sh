export EDITOR=vim VISUAL=vim
export PAGER=less LESS='-R -F -X -i'
export PATH="$HOME/.local/bin:$PATH"
if command -v bat >/dev/null; then
  export MANPAGER="sh -c 'col -bx | bat -l man -p'"
elif command -v batcat >/dev/null; then
  export MANPAGER="sh -c 'col -bx | batcat -l man -p'"
fi
# export DOCKER_HOST=unix://$XDG_RUNTIME_DIR/docker.sock

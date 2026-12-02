# .zshenv — loaded for ALL zsh sessions (interactive, non-interactive, SSH)
# Keep minimal: only PATH and essential env vars

# Homebrew (macOS)
if [[ "$OSTYPE" == darwin* ]] && [[ -d /opt/homebrew ]]; then
  export PATH="/opt/homebrew/bin:/opt/homebrew/sbin:$PATH"
fi

# Rust toolchain (rustup), only where installed
if [[ -f "$HOME/.cargo/env" ]]; then . "$HOME/.cargo/env"; fi

# XON/XOFF off (C-s passthrough: kimi steer / readline i-search). Here, not .zshrc,
# because p10k instant prompt redirects stdin before .zshrc body runs.
if [[ -o interactive && -t 0 ]]; then stty -ixon; fi

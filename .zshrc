#======
# P10K
#======
# direnv's own "loading .envrc" / "export ..." lines are what triggers p10k's
# "console output detected" warning. Loading env vars here, before instant
# prompt's capture window opens, gets that one-time print out of the way
# harmlessly; the hook (registered after the block below) then finds nothing
# changed on the first precmd, so it stays silent on later shells too.
(( ${+commands[direnv]} )) && emulate zsh -c "$(direnv export zsh)"

if [[ -r "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh" ]]; then
  source "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh"
fi

(( ${+commands[direnv]} )) && emulate zsh -c "$(direnv hook zsh)"

# POWERLEVEL9K_CONFIG_FILE must be set before the config is sourced, so that
# `p10k configure` rewrites this file rather than recreating ~/.p10k.zsh.
export POWERLEVEL9K_CONFIG_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/zsh/p10k.zsh"
[[ ! -f "$POWERLEVEL9K_CONFIG_FILE" ]] || source "$POWERLEVEL9K_CONFIG_FILE"

#==========
# Homebrew
#==========
# Resolved once. `brew --prefix` was called 5x below, costing a subprocess each.
if [[ -x /opt/homebrew/bin/brew ]]; then
  BREW_PREFIX=/opt/homebrew
elif [[ -x /usr/local/bin/brew ]]; then
  BREW_PREFIX=/usr/local
fi
export BREW_PREFIX

#=====
# ZSH
#=====

export ZSH="$HOME/.oh-my-zsh"
export ZSH_THEME="powerlevel10k/powerlevel10k"
zstyle ':omz:update' mode reminder
export UPDATE_ZSH_DAYS=30
export LANG=en_US.UTF-8
export LC_ALL=en_US.UTF-8

plugins=(
  git
  docker
  # zsh-vi-mode
  # kubectl   -- dropped: its aliases (k/kgp/kgs) are unused and it sources
  #              completions eagerly, defeating the lazyload below.
  # Kube-ps1  -- dropped: p10k already renders the kubecontext segment.
  zsh-lazyload
  direnv
)

# oh-my-zsh refuses to load completions from group-writable directories and
# prints a warning at every startup -- which also breaks p10k's instant prompt.
# bootstrap fixes the permissions where it can. On a managed machine where the
# directory is not yours to chmod, it drops this marker instead and the check
# is skipped rather than warning forever. Must be set before oh-my-zsh loads.
[[ -f "${XDG_CONFIG_HOME:-$HOME/.config}/zsh/disable-compfix" ]] && ZSH_DISABLE_COMPFIX=true

[[ -e $ZSH/oh-my-zsh.sh ]] && source $ZSH/oh-my-zsh.sh

#=================
# zsh-completions
#=================
# oh-my-zsh already ran compinit. Extend fpath and reuse the dump (-C) instead
# of paying for a second full scan of every completion function.
if [[ -n "$BREW_PREFIX" ]]; then
  FPATH="$BREW_PREFIX/share/zsh-completions:$FPATH"
  autoload -Uz compinit && compinit -C
fi

#=====
# Fzf
#=====
# `fzf --zsh` (fzf 0.48+) emits the key bindings and completions directly, so
# there is no generated ~/.fzf.zsh to install or keep in sync. That file came
# from fzf's old install script and is not tracked, so on a fresh machine this
# line silently did nothing and Ctrl-T / Ctrl-R / Alt-C were dead.
if command -v fzf >/dev/null 2>&1; then
  source <(fzf --zsh)
elif [ -f ~/.fzf.zsh ]; then
  source ~/.fzf.zsh
fi

#=====================
# zsh-autosuggestions
#=====================
[ -f "$BREW_PREFIX/share/zsh-autosuggestions/zsh-autosuggestions.zsh" ] &&
  source "$BREW_PREFIX/share/zsh-autosuggestions/zsh-autosuggestions.zsh"

function zvm_after_lazy_keybindings() {
  bindkey -M vicmd "k" up-line-or-beginning-search
  bindkey -M vicmd "j" down-line-or-beginning-search
}

#=========================
# zsh-syntax-highlighting
#=========================
# Must be sourced last of the zsh plugins.
[[ -e "$BREW_PREFIX/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh" ]] &&
  source "$BREW_PREFIX/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh"

#==================
# Homebrew wrap
#==================
# brew-file's hook: appends newly installed packages to
# ~/.config/brewfile/Brewfile automatically on `brew install`.
if [ -f "$BREW_PREFIX/etc/brew-wrap" ]; then
  source "$BREW_PREFIX/etc/brew-wrap"
fi

#=========
# Aliases
#=========
[[ -e $HOME/.config/aliases/.aliases ]] && source $HOME/.config/aliases/.aliases

#=======
# Other
#=======
export EDITOR='nvim'
export GPG_TTY=$TTY
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"

export GOPATH="$HOME/go"
export GOROOT="$BREW_PREFIX/opt/go/libexec"
export KREW_ROOT="${KREW_ROOT:-$HOME/.krew}"

path=(
  "$HOME/.local/bin"
  "$KREW_ROOT/bin"
  "$BREW_PREFIX/opt/coreutils/libexec/gnubin"
  "$BREW_PREFIX/opt/mysql-client/bin"
  "$BREW_PREFIX/share/google-cloud-sdk/bin"
  "$BREW_PREFIX/opt/python/libexec/bin"
  $path
  "$GOPATH/bin"
  "$GOROOT/bin"
)
# Drop duplicates, then non-existent directories (N-/ glob qualifier).
typeset -U path
path=($^path(N-/))
export PATH

if [ -f "$HOME/.config/sops/age/keys.txt" ]; then
  export SOPS_AGE_RECIPIENTS=$(sed -n -E 's/^# public key: (.*)/\1/p' "$HOME/.config/sops/age/keys.txt")
fi

#=====
# K9s
#=====
export K9S_CONFIG_DIR="$HOME/.config/k9s/"

#============
# Claude Code
#============
# CLAUDE_CONFIG_DIR is exported from ~/.zshenv so that non-interactive and
# GUI-launched shells see it too (see the comment there).

#=====================
# Lazy-loaded completions
#=====================
# Guarded: if the zsh-lazyload plugin failed to install, degrade to no
# completions instead of throwing "command not found: lazyload" on every
# shell start. Run `yadm bootstrap` to repair the plugin.
#
# Also interactive-only: non-interactive shells (e.g. Claude Code's Bash
# tool, which replays a snapshot of function *definitions* rather than
# running a real compinit) never get _comps initialized, so the first
# `compdef` call inside a lazyloaded `source <(... completion zsh)` blows up
# with "compdef:153: _comps: assignment to invalid subscript range" and, via
# the `&&` chain in the placeholder function, silently swallows the real
# command. Skipping registration there just means those shells call the real
# binary directly (no completions needed anyway); interactive terminals are
# unaffected.
if [[ -o interactive ]] && (($+functions[lazyload])); then
  lazyload kubectl -- 'source <(kubectl completion zsh)'
  lazyload helm -- 'source <(helm completion zsh)'
  lazyload ut -- 'source <(ut completions zsh)'
  lazyload yc -- 'source '"$BREW_PREFIX"'/Caskroom/yandex-cloud-cli/*/yandex-cloud-cli/completion.zsh.inc'
elif [[ -o interactive ]]; then
  print -u2 "zshrc: zsh-lazyload missing, tool completions disabled (run: yadm bootstrap)"
fi

#================
# Machine-local
#================
# Employer/machine specific PATH, exports and aliases. Not tracked by yadm --
# this is what keeps the work and personal laptops from bleeding into each other.
[[ -f "$XDG_CONFIG_HOME/zsh/local.zsh" ]] && source "$XDG_CONFIG_HOME/zsh/local.zsh"

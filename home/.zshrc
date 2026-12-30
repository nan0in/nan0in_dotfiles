#美化这里的piano是我自己找的字符画
#
[[ -d "$HOME/.cows" ]] && export COWPATH="$HOME/.cows${COWPATH:+:$COWPATH}"
# 不带参数时使用用户本地句库；显式参数仍原样交给系统 fortune。
fortune() {
  if (( $# == 0 && $+commands[python3] )) && [[ -x "$HOME/.local/bin/shell-quote" ]]; then
    "$HOME/.local/bin/shell-quote" --text
    return $?
  fi
  local quote_dir="${XDG_CONFIG_HOME:-$HOME/.config}/fortune/hitokoto"
  local -a quote_files
  local category
  for category in a b c d i; do
    [[ -r "$quote_dir/$category" && -r "$quote_dir/$category.dat" ]] && quote_files+=("$quote_dir/$category")
  done
  if (( $# == 0 && ${#quote_files} > 0 )); then
    command fortune "${quote_files[@]}"
  else
    command fortune "$@"
  fi
}
if [[ -o interactive ]] && (( $+commands[fastfetch] && $+commands[fortune] && $+commands[cowsay] && $+commands[lolcat] )); then
  if [[ -x "$HOME/.local/bin/shell-quote" ]] && (( $+commands[python3] )); then
    fastfetch --logo none --structure title:os:host:kernel:uptime:shell:terminal:localip:cpu:gpu:colors --data-raw "$("$HOME/.local/bin/shell-quote")" | lolcat
  else
    fastfetch --logo none --structure title:os:host:kernel:uptime:shell:terminal:localip:cpu:gpu:colors --data-raw "$(fortune | cowsay -W 30 -f piano)" | lolcat
  fi
fi
# fastfetch --logo none --data-raw "$(fortune | cowsay -W 30 -f piano)" | lolcat
echo "------------------------------------------------------------------------------"
echo "\n"

export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
export PATH="$HOME/.local/bin:$PATH"
# 保留终端/SSH/tmux 提供的标识，否则 Yazi 无法识别 Kitty 图片协议。
export TERM=${TERM:-xterm-256color}

if [[ -r "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh" ]]; then
source "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh"
fi

# To customize prompt, run `p10k configure` or edit ~/.p10k.zsh.
if [[ -f ~/.p10k.zsh ]] ; then
  source ~/.p10k.zsh
fi

# Path to your Oh My Zsh installation.
export ZSH="$HOME/.oh-my-zsh"

ZSH_THEME="powerlevel10k/powerlevel10k"
#extract--使用x 文件名 进行解压
#z-- z 文件夹 快速跳转到上一次文件夹

plugins=(z git zsh-syntax-highlighting extract web-search jsontools vi-mode zsh-autosuggestions python)

export ZSH_AUTOSUGGEST_STRATEGY=(history completion)

# Custom completions and kitty / kitten completion must be on fpath before
# Oh My Zsh runs compinit.
fpath=("$HOME/.zsh/site-functions" $fpath)
if [[ -d /usr/lib/kitty/shell-integration/zsh/completions ]]; then
  fpath=(/usr/lib/kitty/shell-integration/zsh/completions $fpath)
fi

[[ -r "$ZSH/oh-my-zsh.sh" ]] && source "$ZSH/oh-my-zsh.sh"

# open buffer line in editor
autoload -Uz edit-command-line 
zle -N edit-command-line 
bindkey '^X^E' edit-command-line

# 常规一些配置
if (( $+commands[nvim] )); then
  export SUDO_EDITOR="nvim"
  export EDITOR="nvim"          # 默认编辑器设为 Neovim,也是为了yazi配置的
  export VISUAL="nvim"          # 图形环境备用编辑器
  alias vim='nvim'
else
  export SUDO_EDITOR="${EDITOR:-vi}"
  export EDITOR="${EDITOR:-vi}"
  export VISUAL="${VISUAL:-vi}"
fi
alias gdb="gdb -q"
(( $+commands[ranger] )) && alias ran='ranger'
if (( $+commands[eza] )); then
  alias ls='eza'
elif (( $+commands[exa] )); then
  alias ls='exa'
else
  alias ls='ls --color=auto'
fi

# yazi 退出后同步 shell 当前目录
if (( $+commands[yazi] )); then
  yazi() {
    local tmp="$(mktemp -t "yazi-cwd.XXXXXX")" cwd
    command yazi "$@" --cwd-file="$tmp"
    IFS= read -r -d '' cwd < "$tmp"
    [[ -n "$cwd" && "$cwd" != "$PWD" && -d "$cwd" ]] && builtin cd -- "$cwd"
    rm -f -- "$tmp"
  }

  alias y='yazi'
fi
(( $+functions[compdef] && $+commands[kitten] )) && compdef _kitty kitten

# 常用 UV 别名
alias uvenv='uv venv'
alias uvsync='uv sync'
alias uvadd='uv add'

# 输入法 
export XMODIFIERS="@im=fcitx"
export INPUT_METHOD=fcitx
export GTK_IM_MODULE=fcitx
export QT_IM_MODULE=fcitx
export RANGER_LOAD_DEFAULT_RC=false

# ~/.local/bin is already added to PATH above. Do not source a user-local
# executable named "env": it can shadow /usr/bin/env for every subprocess.

# ----------some convenient fucntions for me------------- 

rm() {
  if echo "$@" | grep -Eq -- '-[a-z]*f.*[a-z]*r|-[a-z]*r.*[a-z]*f'; then
    local targets=()
    for arg in "$@"; do
      if [[ "$arg" != -* ]]; then
        targets+=("$arg")
      fi
    done

    echo -e "\033[1;31m[🚨警告] 你正在尝试使用 rm -rf！\033[0m"
    echo -e "\033[1;33m待删除的目标对象：\033[0m"
    printf "  - %s\n" "${targets[@]}"
    
    echo -n "确认执行？[y/N] "
    read answer
    
    if [[ ! "$answer" =~ ^[Yy](es)?$ ]]; then
      echo "❎ 操作已终止。"
      return
    fi
  fi

  command rm "$@"
}

gdiff() {
    if [ $# -eq 0 ]; then
        git difftool --tool=nvimdiff
    else
        git difftool --tool=nvimdiff "$@"
    fi
}

snap-copy() {
    local tmp_file="/tmp/codesnap_$(date +%s).png"
    codesnap "$@" --output "$tmp_file"

    # 检查文件是否生成成功
    if [[ -f "$tmp_file" ]]; then
        # --type image/png 明确告诉 KDE 这是图片
        wl-copy --type image/png < "$tmp_file"
        # 清理临时文件
        rm "$tmp_file"
        print -P "%F{green}✔ Snapshot copied to KDE clipboard!%f"
    else
        print -P "%F{red}✘ Failed to generate snapshot.%f"
    fi
}

export NVM_DIR="${NVM_DIR:-$XDG_CONFIG_HOME/nvm}"
if [[ -s "$NVM_DIR/nvm.sh" ]]; then
  source "$NVM_DIR/nvm.sh"
  [[ -s "$NVM_DIR/bash_completion" ]] && source "$NVM_DIR/bash_completion"
  nvm use --silent default >/dev/null
fi

# ---- TTY 优化：英文 locale + 大字体 ----
if tty | grep -q '/dev/tty[0-9]'; then
    export LANG=en_US.UTF-8
    export LANGUAGE=en_US
    [ -f /usr/share/kbd/consolefonts/sun12x22.psfu.gz ] && setfont sun12x22 >/dev/null
fi

# man使用nvim阅读
(( $+commands[nvim] )) && export MANPAGER="nvim +Man!"

# tmux添加为默认启动项，并保存上次会话回溯
# if command -v tmux &> /dev/null && [ -n "$PS1" ] && [[ ! "$TERM" =~ screen ]] && [[ ! "$TERM" =~ tmux ]] && [ -z "$TMUX" ]; then
# #    尝试附加到现有会话，如果没有则创建新会话
#    exec tmux new-session -A -s main
# fi

# 为kd设置tmux适配浮动窗口 pop  
if [[ -n $TMUX ]] && (( $+commands[kd] )); then
    __kdwithtmuxpopup() {
        tmux display-popup "kd $@"
    }
    alias kd=__kdwithtmuxpopup
fi

# 可选工具只在安装后加入 PATH。
[[ -d "$HOME/.cargo/bin" ]] && export PATH="$HOME/.cargo/bin:$PATH"
[[ -d "$HOME/.npm-global/bin" ]] && export PATH="$PATH:$HOME/.npm-global/bin"
[[ -s "$HOME/.gvm/scripts/gvm" ]] && source "$HOME/.gvm/scripts/gvm"
(( $+commands[go] )) && export PATH="$PATH:$(go env GOPATH)/bin"

export BUN_INSTALL="${BUN_INSTALL:-$HOME/.bun}"
[[ -s "$BUN_INSTALL/_bun" ]] && source "$BUN_INSTALL/_bun"
[[ -d "$BUN_INSTALL/bin" ]] && export PATH="$BUN_INSTALL/bin:$PATH"
export PNPM_HOME="${PNPM_HOME:-${XDG_DATA_HOME:-$HOME/.local/share}/pnpm}"
[[ -d "$PNPM_HOME/bin" ]] && export PATH="$PNPM_HOME/bin:$PATH"
[[ -d "$HOME/bin" ]] && export PATH="$HOME/bin:$PATH"

# zoxide 
(( $+commands[zoxide] )) && eval "$(zoxide init zsh)"
unset YAZI_ZOXIDE_OPTS
export _ZO_EXCLUDE_DIRS="/mnt:/tmp"

# debuginfod：libdebuginfod 在 gdb 启动时就读环境变量，必须在启动 pwndbg/gdb 之前设好。
# 查不到的库（Ubuntu glibc 在 arch 服务器上永远 404）失败不进缓存，每次启动都会重查。
# export DEBUGINFOD_TIMEOUT=1
# export DEBUGINFOD_RETRY_LIMIT=0

# 本机配置和密钥留在仓库外。
[[ -r "$HOME/.zshrc.secrets" ]] && source "$HOME/.zshrc.secrets"
if [[ -r "$HOME/.zshrc.local" ]]; then
  source "$HOME/.zshrc.local"
fi

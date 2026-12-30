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
# 启动横幅：所有交互 shell 都显示（tmux 内每个新窗口/分屏也会显示，单条语录不会刷屏）。
if [[ -o interactive ]] \
   && (( $+commands[fastfetch] && $+commands[fortune] && $+commands[cowsay] && $+commands[lolcat] )); then
  if [[ -x "$HOME/.local/bin/shell-quote" ]] && (( $+commands[python3] )); then
    fastfetch --logo none --structure title:os:host:kernel:uptime:shell:terminal:localip:cpu:gpu:colors --data-raw "$("$HOME/.local/bin/shell-quote")" | lolcat
  else
    fastfetch --logo none --structure title:os:host:kernel:uptime:shell:terminal:localip:cpu:gpu:colors --data-raw "$(fortune | cowsay -W 30 -f piano)" | lolcat
  fi
  echo "------------------------------------------------------------------------------"
  echo "\n"
fi

# 自己记得改
export XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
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

# kitty / kitten completion must be on fpath before Oh My Zsh runs compinit.
if [[ -d /usr/lib/kitty/shell-integration/zsh/completions ]]; then
  fpath=(/usr/lib/kitty/shell-integration/zsh/completions $fpath)
fi
if [[ -d /Applications/kitty.app/Contents/Resources/kitty/shell-integration/zsh/completions ]]; then
  fpath=(/Applications/kitty.app/Contents/Resources/kitty/shell-integration/zsh/completions $fpath)
fi

[[ -r "$ZSH/oh-my-zsh.sh" ]] && source "$ZSH/oh-my-zsh.sh"

# open buffer line in editor
autoload -Uz edit-command-line 
zle -N edit-command-line 
bindkey '^X^E' edit-command-line

# Ctrl/Option + ←/→ 按单词移动光标（kitty 序列；需先在系统设置里关掉 Mission Control 的 Ctrl+方向键占用）
bindkey '^[[1;5C' forward-word
bindkey '^[[1;5D' backward-word
bindkey '^[[1;3C' forward-word
bindkey '^[[1;3D' backward-word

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
elif [[ $OSTYPE == darwin* ]]; then
  alias ls='ls -G'
else
  alias ls='ls --color=auto'
fi
[[ -x /home/nan0in/tools/BurpSuite/burpsuite_jar/linux/CN_Burp.sh ]] && \
  alias burp='/home/nan0in/tools/BurpSuite/burpsuite_jar/linux/CN_Burp.sh'
# alias checksec="/usr/bin/checksec"

# yazi 退出后同步 shell 当前目录
if (( $+commands[yazi] )); then
  yazi() {
    local tmp="$(mktemp -t "yazi-cwd.XXXXXX")" cwd
    command yazi "$@" --cwd-file="$tmp"
    IFS= read -r -d '' cwd < "$tmp"
    [[ -n "$cwd" && "$cwd" != "$PWD" && -d "$cwd" ]] && builtin cd -- "$cwd"
    rm -- "$tmp"
  }

  alias y='yazi'
fi
compdef _kitty kitten
# ======================
# UV Python 环境配置
# ======================

# 确保本地 bin 目录在 PATH 中 (uv tools)
export PATH="$HOME/.local/bin:$PATH"
# UV_PYTHON 不再固定到 ~/.local/bin/python，避免替代系统 python

# AwdPwnPatcher PYTHONPATH
[[ -d /home/nan0in/pwn/tools/AwdPwnPatcher ]] && export PYTHONPATH=/home/nan0in/pwn/tools/AwdPwnPatcher:$PYTHONPATH
[[ -d /home/nan0in/pwn/tools/Some-of-House ]] && export PYTHONPATH=/home/nan0in/pwn/tools/Some-of-House:$PYTHONPATH

# UV 配置
export UV_CACHE_DIR="$HOME/.cache/uv"
export UV_CONFIG_HOME="$HOME/.config/uv"
# 常用 UV 别名
alias uvenv='uv venv'
alias uvsync='uv sync'
alias uvadd='uv add'

# 自动激活 base venv (不覆盖已激活的环境)
if [[ -z "$VIRTUAL_ENV" && -f "$HOME/.venvs/base/bin/activate" ]]; then
  source "$HOME/.venvs/base/bin/activate"
fi
[[ -x /usr/bin/powerprofilesctl ]] && alias powerprofilesctl='/usr/bin/python /usr/bin/powerprofilesctl'


# 输入法 (Linux/fcitx 环境；macOS 输入法由系统管理，不在此设置)
if [[ $OSTYPE == linux* ]]; then
  export XMODIFIERS="@im=fcitx"
  export INPUT_METHOD=fcitx
  export GTK_IM_MODULE=fcitx
  export QT_IM_MODULE=fcitx
fi
export RANGER_LOAD_DEFAULT_RC=false

# ~/.local/bin is already added to PATH above. Do not source a user-local
# executable named "env": it can shadow /usr/bin/env for every subprocess.

# ----------some convenient fucntions for me------------- 

rm() {
  local arg answer
  local recursive=0 force=0 parsing_options=1
  local targets=()
  for arg in "$@"; do
    if (( parsing_options )); then
      case "$arg" in
        --) parsing_options=0; continue ;;
        --recursive) recursive=1; continue ;;
        --force) force=1; continue ;;
        --*) continue ;;
        -?*)
          [[ "$arg" == -*[rR]* ]] && recursive=1
          [[ "$arg" == -*f* ]] && force=1
          continue
          ;;
      esac
    fi
    targets+=("$arg")
  done

  # Only inspect option arguments, not letters in file paths.
  if (( recursive && force )); then

    echo -e "\033[1;31m[🚨警告] 你正在尝试使用 rm -rf！\033[0m"
    echo -e "\033[1;33m待删除的目标对象：\033[0m"
    printf "  - %s\n" "${targets[@]}"
    
    echo -n "确认执行？[y/N] "
    read -r answer
    
    if [[ ! "$answer" =~ ^[Yy](es)?$ ]]; then
      echo "❎ 操作已终止。"
      return
    fi
  fi

  command rm "$@"
}

# pwncollege file transfer
pwncp() {
    if [ $# -lt 1 ]; then
        echo "用法:"
        echo "  上传文件: pwncp <本地文件> [远程路径]"
        echo "  下载文件: pwncp -r <远程文件> [本地路径]"
        return 1
    fi

    remote_host="hacker@dojo.pwn.college"
    key_path="$HOME/.ssh/key"  
    remote_base="/home/hacker"

    # 把用户输入的远端路径变成绝对路径：
    # - 以 / 开头：认为已经是绝对路径，原样返回
    # - 以 ~ 开头：认为是家目录语义，原样返回（scp 让远端 shell 展开）
    # - 其他：认为是相对 /home/hacker 的路径，自动拼上 remote_base
    _remote_obs(){
      local p="$1" 
      if [[ "$p" == /* || "$p" == ~* ]]; then
        echo "$p"
      else
        p="${p#./}" # 去掉开头的 ./ 
        printf "%s/%s" "$remote_base" "$p"
      fi
    }

    if [ "$1" = "-r" ]; then  # ⚠️ 用单等号，zsh 与 bash 兼容
        # 从远程 -> 本地
        if [ $# -lt 2 ]; then
            echo "错误: 缺少远程文件路径"
            return 1
        fi
        remote_path="$(_remote_obs "$2")" 
        local_path="${3:-.}"  # 默认下载到当前目录
        echo "从 pwn.college 下载 $remote_path 到 $local_path ..."
        scp -i "$key_path" "$remote_host:$remote_path" "$local_path"
        if [ $? -eq 0 ]; then
            echo "✓ 下载成功!"
        else
            echo "✗ 下载失败!"
        fi
    else
        # 本地 -> 远程
        file="$1"
        remote_path="$(_remote_obs "$2")"  
        if [ ! -f "$file" ]; then
            echo "错误: 文件 '$file' 不存在"
            return 1
        fi
        echo "上传 $file 到 pwn.college..."
        scp -i "$key_path" "$file" "$remote_host:$remote_path"
        if [ $? -eq 0 ]; then
            echo "✓ 上传成功!"
        else
            echo "✗ 上传失败!"
        fi
    fi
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
        if [[ $OSTYPE == darwin* ]]; then
            osascript -e "set the clipboard to (read (POSIX file \"$tmp_file\") as «class PNGf»)"
            print -P "%F{green}✔ Snapshot copied to macOS clipboard!%f"
        else
            # --type image/png 明确告诉 KDE 这是图片
            wl-copy --type image/png < "$tmp_file"
            print -P "%F{green}✔ Snapshot copied to KDE clipboard!%f"
        fi
        rm "$tmp_file"
    else
        print -P "%F{red}✘ Failed to generate snapshot.%f"
    fi
}

# 定义代理地址变量
httpproxy=http://127.0.0.1:20171
socksproxy=socks5://127.0.0.1:20170

# 设置使用代理
alias setproxy="export http_proxy=$httpproxy; export https_proxy=$httpproxy; export all_proxy=$socksproxy; echo 'Set proxy successfully'"

# 设置取消使用代理
alias unsetproxy="unset http_proxy; unset https_proxy; unset all_proxy; echo 'Unset proxy successfully'"

# 南大pa
[[ -d /home/nan0in/projects/NJUPA_nan0in/nemu ]] && export NEMU_HOME=/home/nan0in/projects/NJUPA_nan0in/nemu
[[ -d /home/nan0in/projects/NJUPA_nan0in/abstract-machine ]] && export AM_HOME=/home/nan0in/projects/NJUPA_nan0in/abstract-machine

export NVM_DIR="$HOME/.config/nvm"
[ -s "$NVM_DIR/nvm.sh" ] && \. "$NVM_DIR/nvm.sh"  # This loads nvm
[ -s "$NVM_DIR/bash_completion" ] && \. "$NVM_DIR/bash_completion"  # This loads nvm bash_completion
command -v nvm &>/dev/null && nvm use --silent default >/dev/null


# ---- TTY 优化：英文 locale + 大字体 ----
if tty | grep -q '/dev/tty[0-9]'; then
    export LANG=en_US.UTF-8
    export LANGUAGE=en_US
    [ -f /usr/share/kbd/consolefonts/sun12x22.psfu.gz ] && setfont sun12x22 >/dev/null
fi

# >>> mamba initialize >>> (DISABLED - migrated to uv)
# To re-enable mamba temporarily, uncomment below:
# export MAMBA_EXE='/home/nan0in/miniforge3/bin/mamba';
# export MAMBA_ROOT_PREFIX='/home/nan0in/miniforge3';
# __mamba_setup="$("$MAMBA_EXE" shell hook --shell zsh --root-prefix "$MAMBA_ROOT_PREFIX" 2> /dev/null)"
# if [ $? -eq 0 ]; then
#     eval "$__mamba_setup"
# else
#     alias mamba="$MAMBA_EXE"  # Fallback on help from mamba activate
# fi
# unset __mamba_setup
# <<< mamba initialize <<<

# man使用nvim阅读
export MANPAGER="nvim +Man!"

# tmux添加为默认启动项，并保存上次会话回溯
# if command -v tmux &> /dev/null && [ -n "$PS1" ] && [[ ! "$TERM" =~ screen ]] && [[ ! "$TERM" =~ tmux ]] && [ -z "$TMUX" ]; then
# #    尝试附加到现有会话，如果没有则创建新会话
#    exec tmux new-session -A -s main
# fi

# 为kd设置tmux适配浮动窗口 pop  
if [[ -n $TMUX ]]; then
    __kdwithtmuxpopup() {
        tmux display-popup "kd $@"
    }
    alias kd=__kdwithtmuxpopup
fi

# 添加cargo到path->rustlings环境
export PATH="$HOME/.cargo/bin:$PATH"
export PATH="$PATH:$HOME/.npm-global/bin"
export LIBC_DATABASE_PATH="$HOME/.libc-database"

# go path
[[ -s "/home/nan0in/.gvm/scripts/gvm" ]] && source "/home/nan0in/.gvm/scripts/gvm"
(( $+commands[go] )) && export PATH=$PATH:$(go env GOPATH)/bin

# zoxide 
(( $+commands[zoxide] )) && eval "$(zoxide init zsh)"
unset YAZI_ZOXIDE_OPTS
export _ZO_EXCLUDE_DIRS="/mnt:/tmp"
export RVDIFF_HOME="${RVDIFF_HOME:-/home/nan0in/projects/riscv-lab/difftest}"

# source secrets (API keys etc.) — not tracked by git
[[ -f "$HOME/.zshrc.secrets" ]] && source "$HOME/.zshrc.secrets"
export PATH="$HOME/.local/bin:$PATH"

# oslab: fix permissions after Docker build (Docker runs as root, host as nan0in27)
fixoslab() {
    local dir="${1:-/home/nan0in/projects/oslab}"
    docker exec 798c1a238ef9 chown -R 1000:1000 /root/oslab/ 2>/dev/null
    echo "oslab permissions synced"
}


# bun completions
[ -s "/home/nan0in/.bun/_bun" ] && source "/home/nan0in/.bun/_bun"

# bun
export BUN_INSTALL="$HOME/.bun"
export PATH="$BUN_INSTALL/bin:$PATH"

# kimi-code
export PATH="/home/nan0in/.kimi-code/bin:$PATH"
export PATH="$HOME/bin:$PATH"
[[ -x /usr/bin/ksshaskpass ]] && export SUDO_ASKPASS=/usr/bin/ksshaskpass

# opencode
export PATH=/home/nan0in/.opencode/bin:$PATH

# pnpm user-global binaries
export PNPM_HOME="$HOME/.local/share/pnpm"
export PATH="$PNPM_HOME/bin:$PATH"

# Shared Python environment for IDA and HCLI.
export IDAPYTHON_VENV_EXECUTABLE="/home/nan0in/.venvs/base/bin/python3"

# stepcode
case ":$PATH:" in
  *":/home/nan0in/.stepcode/bin:"*) ;;
  *) export PATH="/home/nan0in/.stepcode/bin:$PATH" ;;
esac
case ":$PATH:" in
  *":/home/nan0in/.stepcode/agent/bin:"*) ;;
  *) export PATH="/home/nan0in/.stepcode/agent/bin:$PATH" ;;
esac
# stepcode end

# ICT native HarmonyOS toolchain (user-requested setup)
[ -r /mnt/d/ICT-dev-env/env.sh ] && source /mnt/d/ICT-dev-env/env.sh

# ---- portmap: 把远端服务的端口映射到 localhost ----
# 上游地址与端口写在 ~/.local/share/portmap/portmap.sh（本机脚本，不入库）；
# 需要覆盖上游时在 ~/.zshrc.secrets 里 export RIP=<host>。
# 用法: portmap [status|start|stop|restart]   (默认 status)
portmap() {
  local script="$HOME/.local/share/portmap/portmap.sh"
  [[ -x "$script" ]] || { echo "portmap: 未找到 $script" >&2; return 1; }
  "$script" "${1:-status}"
}

# QODER_DISPATCHER_PATH v1
path=("$HOME/.qoder/entry" ${path:#"$HOME/.qoder/entry"})
export PATH
# END QODER_DISPATCHER_PATH v1

# nan0in_dotfiles

> [!IMPORTANT]
> 已经重装4次Arch Linux，btrfs损坏直接repair修复好了一次 
> 实时证明ext4+lvm是稳定且舒适的

nan0in's dotfiles for Arch Linux — **Hyprland + KDE Plasma + niri/Clavis** 多桌面环境.
使用 [GNU Stow](https://www.gnu.org/software/stow/) 管理共享配置。本机同时使用仓库链接、独立文件和首次安装时复制的模板。

> [!WARNING]
> **已有配置的机器不要直接全量安装、`restow` 或 `--adopt`。** 先看[本机配置与更新注意事项](#本机配置与更新注意事项)。
> 已链接的文件就是正在使用的配置，修改、删除或切换 Git 分支也会影响本机；独立文件则不会随 `git pull` 更新，换机前要另行备份。

## 目录

- **系统**：Arch Linux，ext4 + LVM分区
- **桌面**：[Niri Clavis](https://github.com/StatIndet/quickshell)
- **输入 / 字体**：Fcitx5-Rime + 雾凇拼音 + Mozc；Maple Mono NF CN、霞鹜文楷。

## 本机配置与更新注意事项

以下是维护机的实际部署，不是新安装的默认布局。**同一目录可能一部分跟随仓库，另一部分只保存在本机。**

| 模块 | 跟随仓库的部分 | 本机独立维护的部分 |
|---|---|---|
| Zsh / tmux | `~/.zshrc`、`~/.tmux.conf` | 项目路径、代理、工具链和别名写入 `~/.zshrc.local`。可选的 `~/.zshrc.secrets` 先加载，`.zshrc.local` 最后加载。 |
| Yazi | `~/.config/yazi/plugins/` 等 | `yazi.toml`、`keymap.toml` 和 `~/.local/bin/yazi-image-open` 配套使用；本机 F3 看图依赖这三处，仓库默认不含该绑定。 |
| Waybar / Neovim | Waybar 的 `scripts/`、Neovim 的部分插件配置 | `~/.config/waybar/{config,style.css}`、`~/.config/nvim/lua/{config/node.lua,plugins/lsp.lua}` |
| Hyprland | 如 `conf.d/55-animations.conf` | `conf.d/` 下的环境、屏幕、输入、按键和 `90-local.conf`，以及 `lua/` 下的环境、屏幕和输入配置。 |
| Clavis | `~/.local/src/clavis`、`~/.config/quickshell/clavis` 和部分用户服务链接 | `~/.config/niri-clavis/` 是可写副本。改当前桌面用 `local.kdl` 或设置界面；改仓库模板不会直接更新运行目录。详见 [Clavis 部署说明](wm/clavis/README.md)。 |

换机时还要单独检查 Dunst 的 `dunstrc`、Ambxst 当前配置与预设的 `bar.json`、字体和终端配置。Plasma 的 `~/.config/systemd/user/plasma-plasmashell.service.d/80-nvidia-waywallen.conf` 是本机显卡适配，不要默认搬到其他硬件上。

### 更新前先检查

在仓库根目录比较实际路径。下面第一组在维护机上指向同一文件，第二组是两个独立文件：

```bash
git status --short
realpath -e ~/.zshrc home/.zshrc
realpath -e ~/.config/yazi/yazi.toml config/.config/yazi/yazi.toml
```

- **路径相同**：先在仓库外的持久目录备份实际内容，另记链接目标。清理仓库前先把要保留的功能迁到本机并验证。仅复制链接、备份到 `/tmp` 或依赖 Git 历史，都不能保证找回未提交的内容。
- **路径不同**：先比较差异，按需合并。遇到冲突不要删除本机文件，也不要把整个目录重新链接到仓库。`realpath -e` 报错时先检查文件是否缺失或链接是否失效。
- **检查范围**：`bash install.sh status` 每个包只抽查一个文件；`--dry-run` 只打印计划执行的命令，不会实际检查 Stow 冲突。两者都不能替代逐项核对。

## 快速安装

以下适用于没有同名配置的新环境。先安装 GNU Stow，再克隆仓库并进入根目录：

```bash
git clone git@github.com:nan0in/nan0in_dotfiles.git
cd nan0in_dotfiles
bash install.sh
```

脚本会把 `wm/ambxst`、`config`、`fcitx5`、`home` 四个包 stow 到 `$HOME`，并在缺失时从示例创建 `~/.zshrc.secrets`。

`~/.zshrc.local` 需自行创建，和 `~/.zshrc.secrets` 一样不入库。桌面模板默认不绑定显卡或显示器接口；Clavis 首次安装后可在显示设置中调整布局。

> `theme/` 包含 SDDM/grub 主题，需要 root 权限手动安装，不在脚本范围内。

### 单独 stow / unstow 某个包

```bash
bash install.sh stow config          # 只链接 config 包
bash install.sh unstow home          # 只移除 home 包的符号链接
bash install.sh restow config        # 重新链接（结构调整后使用）
bash install.sh status               # 查看各包链接状态
bash install.sh list                 # 列出所有可用包
bash install.sh --dry-run install    # 预览将要执行的操作
```

默认安装不下载依赖、不改系统主题、不启动或切换桌面。

## Stow 包结构

| 包 | Stow 目标 | 内容 |
|---|---|---|
| `config/` | `~/.config/` | **Hyprland**, **Waybar**, **Dunst**, **Kitty**, Neovim (LazyVim), Ranger, Yazi, fontconfig |
| `fcitx5/` | `~/.config/fcitx5/`, `~/.local/share/fcitx5/` | Fcitx5 profile、Rime 雾凇拼音 (`rime_ice`)、blog-dark 主题 |
| `home/` | `~/` | `.zshrc`, `.p10k.zsh`, tmux 配置 (`~/.tmux.conf` + `~/.tmux/plugins`) |
| `theme/` | `/usr/share/` | SilentSDDM 替换文件 / grub 主题（需 **root** 权限，手动安装） |
| `wm/` | 桌面 Shell 源码与模板 | [Clavis / Ambxst 组织说明](wm/README.md) |
| `wm/ambxst/` | `~/.local/src/ambxst/` | ambxst 源码魔改版（stow 自动链接） |
| `config/.config/ambxst/` | `~/.config/ambxst/` | 用户运行时配置（config 包内） |

### config 包内各模块

```
config/.config/
├── hypr/           # Hyprland 窗口管理器
│   ├── hyprland.conf        # 主入口（按顺序 source 各模块）
│   ├── conf.d/              # 模块化配置（env, monitors, binds, rules, …）
│   ├── scripts/             # 辅助脚本（托盘恢复、额外快捷键注册）
│   ├── dms/                 # DMS 主题模块
│   └── lua/                 # 实验性 Lua 配置
├── waybar/         # 状态栏
│   ├── config               # waybar 配置
│   ├── style.css             # 样式（Catppuccin 配色）
│   └── scripts/              # 自定义脚本（playerctl、录屏状态）
├── dunst/          # 通知守护进程
│   ├── dunstrc               # 主配置
│   └── dunstrc.d/            # Catppuccin 主题
├── kitty/          # 终端模拟器
│   ├── kitty.conf            # 主配置
│   └── *.conf                # 主题变体（dracula, translucent, opaque, dank）
├── nvim/           # Neovim (LazyVim)
├── ranger/         # 文件管理器
└── fontconfig/     # 字体配置
```

## 收集与管理配置文件

### 初次收集已有配置

先按[更新前检查](#更新前先检查)确认文件归属并备份。只将可共享的部分复制到对应包，检查差异，排除本机路径、密钥和运行数据，再决定是否改为链接。

> [!CAUTION]
> `--adopt` 会把目标端已有的文件移进仓库，再用链接替代原文件。此时回退仓库文件也会回退本机正在使用的内容。不要把它当作解决安装冲突的常规步骤。

### Stow 常用操作

| 命令 | 说明 |
|---|---|
| `stow -d <dir> -t <target> <pkg>` | 从 `<dir>` 将 `<pkg>` 链接到 `<target>` |
| `stow -D <pkg>` | 移除 `<pkg>` 的所有符号链接 |
| `stow -S <pkg>` | 创建 `<pkg>` 的符号链接 |
| `stow -R <pkg>` | 移除后重新创建（结构调整后使用） |
| `stow --adopt <pkg>` | 将已有文件移入 stow 并创建符号链接 |

> **冲突处理**：遇到已有配置时先停止，核对真实路径并比较内容。需要保留本机版本时跳过冲突包，不要为了安装成功而删除文件。

### 基础工具

```bash
sudo pacman -S stow git lazygit
```

### Shell

```bash
# oh-my-zsh
sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
# 插件
git clone https://github.com/zsh-users/zsh-autosuggestions ~/.oh-my-zsh/custom/plugins/zsh-autosuggestions
git clone https://github.com/zsh-users/zsh-syntax-highlighting ~/.oh-my-zsh/custom/plugins/zsh-syntax-highlighting
# p10k 主题
git clone --depth=1 https://github.com/romkatv/powerlevel10k.git ~/.oh-my-zsh/custom/themes/powerlevel10k
# 美化工具
sudo pacman -S fortune-mod cowsay lolcat fastfetch
# ls 替代 & 路径跳转
sudo pacman -S eza zoxide
# uv Python 包管理器
curl -LsSf https://astral.sh/uv/install.sh | sh
```

#### 启动语录

`home/` 包包含 `~/.local/bin/shell-quote`；新旧文库统一由 `config/` 包管理，
存放在 `~/.config/fortune/`。安装或重新 stow `home config` 后，新交互式
zsh 启动时使用本地语录，保留 piano 字符画、fastfetch 和 lolcat；不发起网络请求。
需要 Python 3，以及上面的 `fortune-mod cowsay lolcat fastfetch`。

在 shell 中直接运行 `fortune` 也按 `~/.config/fortune/settings.json` 的权重抽取本地句库；显式传入参数时
保持系统 fortune 的行为（例如 `fortune /usr/share/fortune/computers`）。

- 来源：[一言官方句库](https://github.com/hitokoto-osc/sentences-bundle)。
- 抽取权重：英语计算机 25%、英语网安 20%、心理学 2%、日语 20%、中文 ACG 23%、中文文学 / 诗词 5%、旧文库 5%。
- 仅保留含中文、正文 2–60 字的短句，去重并保留作者 / 作品出处。
- 按终端显示宽度换行，避免 cowsay 按 UTF-8 字节截断中文。
- `upstream/` 保留原始 JSON；`manifest.json` 记录上游 commit、SHA-256 和数量。
- 上游数据及转换结果按随附的 **AGPL-3.0** 许可提供，不适用本仓库的 MIT 许可。
  原始句子的著作权说明见同目录 `UPSTREAM_README.md`；转换脚本源码随仓库提供。

在仓库根目录更新句库（仅此步骤联网，需要 `strfile`）：

```bash
python3 scripts/update-hitokoto.py
python3 scripts/update-extra-fortunes.py
```

句库目录已链接时无需重新安装整个 `home` 或 `config` 包。若新增文件未出现在本机，先检查目录和文件的链接关系。

缺少本地句库时回退到系统 fortune；缺少新脚本时保留原启动显示逻辑。

```bash
~/.local/bin/shell-quote --list
~/.local/bin/shell-quote --category japanese
~/.local/bin/shell-quote --text --category security
# 仅用已下载原始文件重建，不联网
python3 scripts/update-extra-fortunes.py --offline
```

### 终端

```bash
sudo pacman -S kitty
```

### tmux

```bash
sudo pacman -S tmux xclip       # xclip 用于系统剪切板集成
```

dotfiles 会通过 `home/` 包管理 `~/.tmux.conf` 和 `~/.tmux/plugins`。

```bash
# 插件管理器 & 插件
git clone https://github.com/tmux-plugins/tpm ~/.tmux/plugins/tpm
git clone https://github.com/tmux-plugins/tmux-resurrect ~/.tmux/plugins/tmux-resurrect
git clone https://github.com/tmux-plugins/tmux-sensible ~/.tmux/plugins/tmux-sensible
git clone https://github.com/dracula/tmux ~/.tmux/plugins/dracula
# tmux-thumbs（需要 Rust）
sudo pacman -S rust
git clone https://github.com/fcsonline/tmux-thumbs ~/.tmux/plugins/tmux-thumbs
~/.tmux/plugins/tmux-thumbs/tmux-thumbs.sh
# 安装后在 tmux 中按 prefix + I 加载所有插件
```

### 编辑器 (Neovim)

```bash
sudo pacman -S neovim make cmake   # avante.nvim 需要 cmake
yay -S kd                          # nan0in-plugins.lua 中的翻译工具
# 字体：Maple Mono NF CN
mkdir -p ~/.local/share/fonts/MapleMono
curl -L -o /tmp/MapleMono-NF-CN-v1780677570.zip https://github.com/nan0in/maple-font/releases/download/v1780677570/MapleMono-NF-CN.zip
unzip -n /tmp/MapleMono-NF-CN-v1780677570.zip -d ~/.local/share/fonts/MapleMono/
fc-cache -fv
```

### 输入法

```bash
sudo pacman -S fcitx5 fcitx5-chinese-addons fcitx5-configtool fcitx5-qt fcitx5-gtk fcitx5-rime
yay -S rime-ice-git
```

本仓库在 `fcitx5/` 包中管理 Fcitx5 profile 和 Rime 用户补丁：

- 输入法引擎：`rime`
- Rime schema：雾凇拼音 `rime_ice`
- 用户补丁：`~/.local/share/fcitx5/rime/default.custom.yaml`

部署后可执行：

```bash
rime_deployer --build ~/.local/share/fcitx5/rime /usr/share/rime-data ~/.local/share/fcitx5/rime/build
cd ~/.local/share/fcitx5/rime && rime_deployer --set-active-schema rime_ice
fcitx5-remote -r
```

### SDDM

```bash
# 基础主题
git clone https://github.com/uiriansan/SilentSDDM /tmp/SilentSDDM

# 字体：LXGW WenKai / 霞鹜文楷
sudo pacman -S ttf-lxgw-wenkai
```

`theme/sddm/` 中保存的是 SilentSDDM 的替换文件：

- `16_10.png`：登录背景
- `nan0in.conf`：SilentSDDM 配置覆盖，字体使用 `LXGW WenKai`

手动安装时，将 SilentSDDM 放入 `/usr/share/sddm/themes/`，先备份同名文件，再用本仓库中的 `nan0in.conf` 和 `16_10.png` 替换对应主题文件。

### GRUB

`theme/grub/blackice/` 保存当前使用的 GRUB 主题：

- 原主题：[TomorrowX6/arch-grub](https://github.com/TomorrowX6/arch-grub)
- 背景：`nan0in_banner.png`
- 字体：Maple Mono NF CN（`.pf2` 已内置）
- 分辨率：使用自动选择，按需在本机调整。

手动安装：

```bash
# 在仓库根目录执行
sudo cp -r theme/grub/blackice /boot/grub/themes/
sudo sed -i 's|^#*GRUB_THEME=.*|GRUB_THEME="/boot/grub/themes/blackice/theme.txt"|' /etc/default/grub
sudo grub-mkconfig -o /boot/grub/grub.cfg
```

### 文件管理

```bash
sudo pacman -S yazi ranger btop
# yazi 预览
sudo pacman -S chafa ffmpegthumbnailer poppler
yay -S resvg
# yazi 插件：进入 yazi 后运行 ya pkg install
```

### 其他工具

```bash
# Go 版本管理
bash < <(curl -s -S -L https://raw.githubusercontent.com/moovweb/gvm/master/binscripts/gvm-installer)
# Node.js 版本管理
curl -o- https://raw.githubusercontent.com/nvm-sh/nvm/master/install.sh | bash
# Python 环境 (miniforge3)
curl -L -O "https://github.com/conda-forge/miniforge/releases/latest/download/Miniforge3-$(uname)-$(uname -m).sh"
bash Miniforge3-$(uname)-$(uname -m).sh
# 音乐
yay -S go-musicfox
```

# 配置说明

### 个人定制功能

| 配置 | 功能 |
|---|---|
| [Herdr](config/.config/herdr/config.toml) | Dracula 主题、tmux 风格分屏与 Alt 窗格导航 |
| [IDA 主题](home/.local/share/ida-theme/) | Dracula 配色、Maple Mono 字体定制 |
| [Neovim](config/.config/nvim/lua/) | Markdown 渲染、公式预览、图片粘贴、200 列阅读区、F5 编译、翻译、Conform 格式化、tmux 联动 |
| [Yazi](config/.config/yazi/) | Git 状态、Starship、圆角边框、压缩包预览、[本地与 SSH 看图](config/.config/yazi/IMAGE-VIEWING.md)及 WPS/VLC/浏览器打开规则 |
| [tmux](home/.tmux.conf) | tmux-fzf、Vim 窗格导航、自定义 Alt 快捷键 |
| [Shell](home/.zshrc) | Yazi 退出同步目录、uv 别名、按需加载开发工具和本地配置 |
| [Zen 外观](config/.config/zen-clavis/) | 透明侧栏、Clavis 配色联动；仅外观配置，不包含浏览数据 |

### 桌面

目前使用 Niri的clavis
正常登录原 **Niri** 项即使用 Clavis；不新增会话入口或自定义 PATH 命令。
由 `scripts/setup-clavis.sh` 的冲突检查安装流程管理。

本仓库使用的私有 niri compositor 补丁单独发布为 fork：

- [nan0in-niri-edge](https://github.com/nan0in/nan0in-niri-edge)（基于 [StatIndet/niri-edge](https://github.com/StatIndet/niri-edge)）
- 修改点 / 参考 / 原项目：[NAN0IN.md](https://github.com/nan0in/nan0in-niri-edge/blob/nan0in/NAN0IN.md)
- 上游 niri：[YaLTeR/niri](https://github.com/YaLTeR/niri)
- 本仓库内的固定来源、补丁与 systemd drop-in：`wm/niri-edge/`

- [完整入门与使用手册（网页版）](wm/clavis/docs/START-HERE.html)
- [安装总览](wm/clavis/README.md)
- [配置结构、覆盖顺序和定制入口](wm/clavis/docs/CONFIGURATION.md)
- [当前全部快捷键](wm/clavis/docs/KEYBINDINGS.md)

已按个人选择恢复 Super+L 锁屏、Super+J 布局显示切换，方向键为主导航。

### 输入法

[Fcitx5 Rime / 中州韵](https://github.com/fcitx/fcitx5-rime) + 雾凇拼音 `rime_ice` + blog-dark 主题（Tokyo Night 毛玻璃磨砂暗色）

<img width="822" height="88" alt="fcitx5" src="https://github.com/user-attachments/assets/a443702c-10c0-497e-85aa-71b569a378a5" />

### tmux

![tmux](https://github.com/user-attachments/assets/55f1aab9-9410-4d43-baa1-43b8adfee067)

### Neovim (LazyVim)

- antigravity for vibe coding
- opencode / oh-my-opencode / codex
- cc-switch 配色切换

<img width="2559" height="1525" alt="nvim" src="https://github.com/user-attachments/assets/66219859-57b6-4cb9-ba96-98dc43703fc5" />

<img width="2560" height="533" alt="nvim-status" src="https://github.com/user-attachments/assets/00cf4ff4-967d-4332-902b-11a197449254" />

## Kitty (终端模拟器)

- 主配置：`kitty/kitty.conf`
- 主题变体：
  - `dracula.conf` — Dracula 配色
  - `translucent.conf` — 半透明背景
  - `opaque.conf` — 不透明背景
  - `dank-tabs.conf` — Dank Neon 标签页主题
  - `dank-theme.conf` — Dank Neon 配色
  - `background.conf` — 独立背景配置
  - `diff.conf` — diff 高亮配色
Shell: oh-my-zsh + powerlevel10k，字体: [Maple Mono NF CN](https://github.com/nan0in/maple-font/releases/tag/v1780677570) + [LXGW WenKai / 霞鹜文楷](https://github.com/lxgw/LxgwWenKai)

## 常用软件

| 工具 | 用途 |
|---|---|
| wps-office | 替代 Microsoft Office |
| draw.io+[exclidraw](https://github.com/excalidraw/excalidraw) | 绘图 |
| drawpen | 快速批注 |
| goldendict+[kd](https://github.com/Karmenzind/kd) | 字典与快速终端字典 |
| IMHEX | 十六进制编辑器 (类 010editor) |
| yazi | 文件管理 |
| btop | 进程管理 |
| VLC | 视频播放 |
| [go-musicfox](https://github.com/go-musicfox/go-musicfox) | 命令行音乐 |
| xiling vivado | FPGA 开发 |
| [思源笔记](https://github.com/siyuan-note/siyuan)| 主笔记软件| 
| meld | 文件diff工具 |
| zen browser | 更加激进，界面和UI美观并且实用的浏览器|
| Zotero | 文献管理，与浏览器联动|
| 1password| 密码管理|
| nautilus | 默认文件管理|

# 已弃用 

## Hyprland (窗口管理器) 目前已弃用，可用但版本过时

配置文件入口为 `hyprland.conf`，按顺序加载各模块：

```
hyprland.conf
├── 00-vars.conf       # 基础变量（$mainMod, $terminal 等）
├── 10-env.conf        # 环境变量（XDG, GTK, QT, fcitx5）
├── ambxst generated   # 自动生成的窗口装饰主题
├── 20-monitors.conf   # 显示器配置
├── 30-startup.conf    # exec-once（waybar, dunst, swww 等）
├── 40-input.conf      # 键盘、鼠标、触控板
├── 45-colors.conf     # DMS 颜色变量 + groupbar 着色
├── 50-look.conf       # 外观（圆角、间距、模糊）
├── 55-animations.conf # 动画效果
├── 60-binds.conf      # 快捷键
├── 70-rules.conf      # 窗口规则
└── 90-local.conf      # 本机覆盖（临时测试用）
```

- **快捷键**：主修饰键为 `SUPER`（Windows 键）
- **终端**：`SUPER + Return` → kitty
- **应用启动器**：`SUPER + D` → wofi
- **ambxst 面板**：`SUPER + SHIFT + C` 打开配置面板
- **托盘恢复**：`SUPER + SHIFT + B`（执行 `~/.config/hypr/scripts/recover-tray.sh`）
- 更多快捷键见 `conf.d/60-binds.conf`



### ambxst (窗口装饰与面板)

[ambxst](https://github.com/Axenide/Ambxst) 是基于 Quickshell 构建的 Hyprland 桌面面板，提供：
- 毛玻璃液态窗口装饰
- 配色方案预设切换
- 工作区管理、启动器、系统托盘

本仓库保留一份可直接安装的魔改源码，同时把魔改版单独发布为 fork——目前是旧版

- 独立 fork：[nan0in-ambxst](https://github.com/nan0in/nan0in-ambxst)
- 修改点 / 参考 / 原项目：[NAN0IN.md](https://github.com/nan0in/nan0in-ambxst/blob/nan0in/NAN0IN.md)
- 上游原项目：[Axenide/Ambxst](https://github.com/Axenide/Ambxst)


#### 桌面环境 (Hyprland)

```bash
# 窗口管理器 & 核心组件
sudo pacman -S hyprland xdg-desktop-portal-hyprland qt5-wayland qt6-wayland

# 状态栏 & 应用启动器
sudo pacman -S waybar wofi

# 通知守护进程
sudo pacman -S dunst libnotify

# 壁纸管理
sudo pacman -S swww

# 截图 & 批注
sudo pacman -S grim slurp swappy

# 剪贴板管理
sudo pacman -S wl-clipboard cliphist

# 锁屏 & 登出界面
sudo pacman -S hyprlock wlogout

# 亮度 / 音量控制
sudo pacman -S brightnessctl pamixer

# 网络 & 蓝牙托盘
sudo pacman -S network-manager-applet blueberry bluetuith
```


#### 仓库中的 ambxst 文件

| 路径 | 内容 |
|---|---|
| `wm/ambxst/`（stow 包） | 完整 ambxst 源码（stow 到 `~/.local/src/ambxst/`） |
| `config/.config/ambxst/` | 用户运行时配置 |
| `config/.config/ambxst/presets/nan0in_liquid/` | 当前 Liquid Glass 预设 |

#### 魔改内容（摘要）

- **主题系统**：GTK / Qt / cursor / icon 主题字段与 ThemePanel 控件
- **启动器**：内置计算器 `=` 与单位转换 `cv` 标签页、工具菜单和 IPC
- **布局**：Float 伪布局，联动 Hyprland 工作区浮动切换脚本
- **Assistant**：移除侧栏、快捷键和全屏输入抓取
- **Compositor**：移除 quickshell 全局 blur / blur_popups / ignorealpha layer rule
- **稳定性**：IPC FIFO watchdog、锁屏/休眠 watchdog、蓝牙计数、OSD 首事件抑制
- **预设**：`assets/presets/new-liquid` 与 `presets/nan0in_liquid`（参考 Horizon0427 Liquid Glass）

完整文件清单与参考链接见 fork 的 `NAN0IN.md`。

### 新机器安装

```bash
# 方式一：使用 dotfiles 内置源码（install.sh 自动 stow 到 ~/.local/src/ambxst/）
cd ~/.local/src/ambxst && bash install.sh

# 方式二：单独 clone fork
git clone https://github.com/nan0in/nan0in-ambxst ~/.local/src/ambxst
cd ~/.local/src/ambxst && bash install.sh
```

dotfiles 内置源码与 fork 的 `nan0in` 分支核心源码保持同步；不 clone fork 也能直接安装。


#### Waybar (状态栏)

- 配置：`waybar/config`
- 样式：`waybar/style.css`（Catppuccin Mocha 配色）
- 自定义模块：
  - `scripts/playerctl/playerctl.sh` — 媒体播放控制
  - `scripts/wlrecord.sh` — 录屏状态指示

#### Dunst (通知)

- 主配置：`dunstrc`
- 主题切换：`dunstrc.d/` 下的 Catppuccin 四变体（Latte / Frappe / Macchiato / Mocha）
- Hyprland 子地图通知：`dunstrc.d/00-hyprland-keybind-submap.conf`

### 截图

![](assets/hypr.png)

### 预设切换

在 ambxst 面板中 `SUPER+SHIFT+C` → 选择预设。当前预设保存在 `~/.config/ambxst/presets/active_preset`。


# License

MIT（Clavis 源码遵循其 GPL-3.0 许可证；第三方一言句库、转换数据和其他文库见各自来源与许可说明）。

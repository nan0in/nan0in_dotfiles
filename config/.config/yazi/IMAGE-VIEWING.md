# Yazi 图片查看

同时安装 `config` 和 `home` 包。图片打开器 `~/.local/bin/yazi-image-open` 需要 Python 3。

- 本地按 Enter：Linux 使用 `xdg-open`，macOS 使用「预览」。
- SSH 会话按 Enter：通过远端的 `kitten icat` 将图片传到支持 Kitty 图片协议的终端显示，按键返回 Yazi。无需配置特定主机名或下载脚本。

如果 SSH 预览异常，先确认 shell 没有覆盖终端提供的 `TERM`。修正后从新终端重新连接，再启动 Yazi。

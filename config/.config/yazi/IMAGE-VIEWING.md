# SSH 图片查看（Mac Kitty → Lenovo-shell）

`.zshrc` 必须保留终端提供的 `TERM`，不能强制覆盖为
`xterm-256color`。更改后在 Mac 新开 Kitty 窗口，再连接
`ssh Lenovo-shell`，重新启动 Yazi。不要在已有 shell 中只重新 source：
已经丢失的终端标识不会自动恢复。

- 右侧预览：由 Yazi 的 Kitty 图片适配器直接显示。
- Enter：SSH 内使用 `kitten icat` 整屏显示；按键退出后返回 Yazi。
- F3：生成原图链接，在 Kitty 中 Ctrl+Shift 点击链接，在 Mac
  下载原文件并使用「预览」打开；随后 Enter 返回 Yazi。
- Shift+O：也可从打开方式列表选择 `Mac Preview (click link)`。

Mac 的 `kitty/open-actions.conf` 只处理 `file://Lenovo-shell/` 链接。
下载仍使用现有 SSH 配置的跳板机，不开启远程控制、GUI 转发或常驻服务。

也可在 Mac 本地终端运行：

```sh
~/.local/bin/lenovo-image '/home/nan0in/图片目录/图片.png'
```

原图保存在 `~/Library/Caches/lenovo-images/`，每次使用独立目录，不覆盖
同名文件。需要腾出空间时可以手动清理此缓存。

依赖：两端 Python 3、Mac 的 `scp` /「预览」、Lenovo 的 `kitten`。
安装时将 `home/.local/bin/yazi-image-open` 链接到两端的 `~/.local/bin/`，
将 `home/.local/bin/lenovo-image` 链接到 Mac 的 `~/.local/bin/`。

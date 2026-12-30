# 私有 niri-edge

来源和固定提交见 [UPSTREAM](UPSTREAM)。只将真正的 compositor 放到
`~/.local/opt/niri-edge/bin/niri`，不替换 `/usr/bin/niri`，不创建自定义登录 session 或启动包装器。
本机正常 Niri 登录已经使用这一版，IPC 报告原生最小化、scale / genie 动画能力。
Clavis 到 compositor 的最小化／恢复已在独立真实窗口上验证。

从 dotfiles 仓库根目录执行：

```sh
python3 scripts/setup-niri-edge.py build
python3 scripts/setup-niri-edge.py enable
python3 scripts/setup-niri-edge.py check
# 换基线前先验证补丁能否干净应用（只读，不安装任何东西）：
python3 scripts/setup-niri-edge.py preflight
python3 scripts/setup-niri-edge.py preflight --commit <候选提交>
# 恢复发行版 compositor（下次登录，不重启当前桌面）：
python3 scripts/setup-niri-edge.py disable
```

构建使用干净的固定提交缓存和校验清单；必要的 libclang / resource headers 位于用户缓存，
不安装系统编译器。启用前验证实际 profile，不覆盖个人 systemd drop-in。
回退保留 Clavis 的独立 profile 与全部个人设置。

## 本地原生桌面补丁

`patches/` 按顺序应用到固定干净提交的独立归档，不改原始源码缓存：
`0001-native-desktop.patch`、`0002-block-out-hide-kind.patch`（上游 `689c1e91` / PR #4800 的移植，
只含代码与默认配置，不含文档）、`0003-switch-to-libdisplay-info-rs-0.4.0-fork.patch`。
构建版本为 `26.04 (clavis-native-1 block-out-hide-1 b2aaeb3)`；安装清单记录原提交、补丁和二进制 SHA-256。
修改过的缓存／二进制／个人 drop-in 会被保留并报错，不自动覆盖。

- 单独 Super 轻按松开（≤600 ms）触发；组合键、其他修饰键、指针、锁屏等取消。
  Super 按下／松开仍完整转发客户端；左右 Super 均支持，不依赖虚拟键盘全局监听。
- `window-rule { dim 0.08; }` 仅降低窗口 RGB，保留 alpha 与背景 blur。
- 原生最小化及动画能力来自 fork 基线，不是本地补丁。
- `block-out-from "screencast" kind="hide"` 来自 `0002`，让 obs-exclusion-capture 的官方语法在本合成器上可用。
- `0003` 仍然需要：当前基线要 libdisplay-info 0.3.0，系统是 0.4.0；基线越过上游 #4916（2026-12-17）后可删除。

补丁集合变化后，`enable` / `check` 会要求先重新 `build`，这是预期行为。

已删除的补丁及原因：

- OBS 透明排除（`screencast-omit`）：已被 `0002` 的官方 `kind="hide"` 取代。
- 标题回退（`capture-title-2`）：上游没有"只在录屏显示"的图层能力，改为用 layer-rule 在录屏中隐藏标题。

## 升级与预检

`preflight` 把候选提交取到缓存并导出到临时目录，按顺序对每个补丁执行 `git apply --check`，
报告第一个失败的补丁与 hunk；不修改固定 checkout、已打补丁的源码、清单或已安装二进制。
换基线（改 `UPSTREAM` 的提交）时 `build` 会自动 fetch 并 checkout 新提交；补丁失败时会清掉半成品目录，
不会留下"未托管"的残留。补丁缓存键现在包含基线提交，只换基线不会复用旧的已打补丁源码。

已知情况：当前基线 `b2aaeb3` 相对上游 main 落后较多。fork 中 8 个 capture / damage-tracker 提交
是上游 PR #4599 的 rebased 快照，升级时可以直接丢弃；`0001` 对上游 main 有 3 个 hunk 需要手工刷新
（`src/input/mod.rs` 的 `on_keyboard` 重构、`src/niri.rs` 字段偏移、`src/tests/binds.rs` 锚点移动）。

## 录屏排除

录屏排除已迁到独立项目 obs-exclusion-capture，使用官方 niri 语法加 `niri validate` 能力探测。
本合成器通过 `0002` 提供 `kind="hide"`，不再提供 `screencast-omit`；profile 配置里若还留有旧的托管块，
必须先删除，否则合成器会让整份配置校验失败。`enable` 检测到这条旧规则会直接拒绝，
不会把校验失败的配置交给下一次登录。标题隐藏改用 layer-rule。

新二进制已私有安装，**下次正常 Niri 登录生效**，当前 compositor 未重启。
原生输入契约 6 项、配置 24 项通过；独立真实窗口像素验证了 dim 保留 alpha。
关闭私有版前安装器会移除自己生成的 dim 规则，再选择发行版；手改规则保持保护。

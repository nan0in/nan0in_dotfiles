# NyxNiri / Nyxuri 分析与本机窗口动画

## 参考版本与范围

原地址 [ech678/NyxNiri](https://github.com/ech678/NyxNiri) 已重定向为 Nyxuri。
本次只读分析固定提交 `cca8a8b5d0d8aacb896e35c4568b376845a1c130`，不运行其安装器、脚本或服务。
分析覆盖项目 README、模块/部署清单，Niri 入口、布局、规则、特效、光晕、动画及个人覆盖入口；
不把 Shell 演示效果误认为合成器窗口动画。参考副本与验证记录保存在
`/home/nan0in/.local/state/clavis/continue-20261024-205907/`。

## 架构与本机差异

- Nyxuri 使用 Python 模块化部署引擎，Niri、Noctalia、实验性自带 Shell、主题、终端、输入法等分为独立单元。
- 它按入口拆分 `monitor.kdl`、`effects.kdl`、`layout.kdl`、`glow.kdl`、`animations.kdl`、`rules.kdl` 和 `binds.kdl`，最后读取 `__custom__.kdl`。
- 更新保留 `__custom__` 路径、显示器和若干运行时生成文件。本机继续沿用自己的安装清单保护、独立可写 profile 与 `local.kdl`，不替换部署系统。
- 配色与工具围绕 Noctalia/其 Shell，本机继续使用 Clavis、Matugen、Waywallen；不引入第二套面板、登录会话、热键或主题管理器。
- 特效包含透明、模糊、阴影及应用特定规则。本机已有 RGB dim、alpha 保留和微晕，不照抄其全局 opacity/blur，避免破坏个人背景效果。
- 它并非“所有程序默认浮动”：仅对 Quickshell、Nautilus、计算器、画中画等应用设浮动，也显式让部分设置程序平铺。
  本机已按后续澄清撤销全局默认浮动，恢复此前个人及应用规则；不另行套用参考项目的浮动应用名单。

## 实际采用的动画参数

来自固定版本 [animations.kdl](https://github.com/ech678/Nyxuri/blob/cca8a8b5d0d8aacb896e35c4568b376845a1c130/units/niri/animations.kdl)。
这是 Niri 原生时间/弹簧配置，不是额外窗口着色器，也不需要新合成器或守护进程。

| 动作 | 参数 |
| --- | --- |
| 打开窗口 | 150 ms，ease-out-expo |
| 关闭窗口 | 150 ms，ease-out-quad |
| 工作区切换 | damping 0.8，stiffness 523 |
| 横向视图移动 | damping 0.85，stiffness 423 |
| 窗口移动 | damping 0.75，stiffness 323 |
| 调整大小 | damping 0.85，stiffness 423 |
| 配置通知 | damping 0.65，stiffness 923 |
| 截图 UI | 200 ms，ease-out-quad |
| 概览 | damping 0.85，stiffness 800 |

保留 Clavis 自有 `clavis/minimize-animation.kdl`，不覆盖程序坞最小化策略。
当前 Niri 解码器按字段合并不同 include 中的动画块，原生解析和包含最小化配置的隔离运行均通过。

## 使用与定制

新增文件：`~/.config/niri-clavis/desktop-motion.kdl`。
它在 `personal-base.kdl` **之前** include；后续应用规则和最终 `local.kdl` 保持优先。
已移除新增的全局浮动规则及 65%/70% 尺寸默认值；新窗口恢复此前平铺／应用专用浮动设置。
只影响后续新窗口，当前已打开窗口不被搬动、重排或重启。

- `Super+Shift+V`：当前窗口在浮动/平铺之间切换，原快捷键未更改。
- 原有 `Super+L` 锁屏、`Super+J` 布局及方向键导航保留。
- 按应用定制：在 `local.kdl` 增加规则，例如：

```kdl
window-rule {
    match app-id="^APP_ID$"
    open-floating false
}
```

`APP_ID` 用 `niri msg -j windows` 中的 app_id 填写。调整动画只编辑 `desktop-motion.kdl` 对应字段。
后续安装会保护手改文件；禁用整组默认可注释入口中的 `desktop-motion.kdl` include。
原入口与安装清单备份位于上述记录目录的 `deployment-before/`。

## 验证边界

完整候选和实际部署的 profile 均经当前私有 Niri 解析通过；隔离嵌套 Niri 中真实创建两个窗口，
上一轮确认默认浮动、后续指定规则可保持平铺；本轮已撤销该全局浮动规则，仅保留动画。19 个个人/设置文件哈希未变，未重启 Niri 或应用。

Waywallen 壁纸过渡与上述“应用窗口动画”是两条链路。支持原生过渡的 Waywallen
优先由显示后端保留当前 GPU 画面，在新帧就绪后直接播放 `grow`（圆形扩展）或 `fade`，
而不是新图显示后再盖回旧图。管理窗口、自动轮换和 Clavis 上一张/下一张因此共用同一
过渡。已用 Waywallen 0.5.0 与 AppImage 内的 layer-shell 0.4.3 隔离验证圆形扩展。

`WaywallenService` 通过 `scripts/system/waywallen_transition.py` 探测控制 API 的
`GlobalSettings.transition`：Disc 映射为 Grow，Fade/None 对应原生值；仅更新类型和
时长，并原样保留其他全局字段、圆心、插件设置。写入后读取确认，失败显示错误并限速
重试；旧 daemon 缺少该字段时只读返回，不发送设置写入。原生路径禁用 Clavis 覆盖层，
避免双重过渡。类型/时长随 Clavis 设置同步；原生目前使用 InOutCubic，不接受自定义
Bézier，界面明确提示并隐藏曲线编辑器。原生模式不提供 Random（旧 Random 归一为 Grow）。

旧 Waywallen（如 0.3.3）仍保留 Clavis 发起切换的覆盖层兜底：图片使用原图，
视频/场景先按屏 `grim -o` 抓旧画面；所有输出解码完成并提交两帧后才调用 Next/Previous。
唯一动画时钟、按壁纸 ID 去重和禁止迟到通知重铺旧图继续保留。旧后端的管理窗口/自动
轮换仍不补播覆盖层；要让这些入口也有圆形过渡，需升级 daemon 与匹配的 layer-shell。
升级/重启需用户确认，源码修改与隔离验证不会自行替换正在运行的 Waywallen。
用户确认后已将本机升级至 Waywallen 0.5.0 / layer-shell 0.4.3；双屏连接正常，
原生 Grow 为 1800 ms，现有库、插件及旧配置值保留，未重启 Niri 或 Clavis。


刷新后 Clavis 按当前壁纸正常重新生成了 `window-appearance.json` 的壁纸色缓存与对应微晕 KDL；
其余 17 个受保护文件仍与部署前哈希一致。未回写或替换个人基础配置。

# 可视化教学与跨平台 HTML 设计指南

> 供 `domain-growth-mentor` 技能按需查阅：把高密度的跨领域知识变成“一眼看懂、可点击交互、跨端零兼容问题”的 HTML 可视化卡片或交互沙盘。

---

## 1. 五大高信息密度教学可视化模板（按场景选用）

| 场景 | 推荐视觉形式 | 为什么比纯文字强 |
|---|---|---|
| **Java 思维 vs 新技术栈对照** | 双栏对比表 + 点击展开避坑红线 | 一眼看清“哪里一样、哪里本质不同”，无需翻找大段 prose |
| **系统架构 / 多进程安全边界 / 流式帧时序** | 分层 SVG 泳道图 / 节点连线图（悬停或点击高亮链路） | 10 秒理清主进程、渲染进程、Core、DSH 令牌与数据走向 |
| **商业定价 / AI Token 毛利与回本测算** | 滑块交互试算器（调客单价/日活/Token 消耗，实时看毛利率与盈亏平衡点） | 自己动手拖两下就真正理解单位经济模型 |
| **开源协议 / 法律合规 / 权限矩阵** | 状态标签矩阵 + 高危红线筛选器 | 高亮红黄绿风险等级，直观避免法律与版权踩雷 |
| **方案核验与验收清单** | 交互式 CheckList（勾选打钩 + 复制反问话术） | 直接拿去验收外包、协作方或审查另一个 AI 的方案 |

---

## 2. 双模式跨平台 HTML 硬规范

### 模式 A：Antigravity 内嵌模式（优先用内置 `generative_ui`）
当宿主 Agent 是 Antigravity 时，遵循 `generative_ui` 规范：
1. 引入唯一允许的 Tailwind 脚本：`https://www.gstatic.com/antigravity/web/dev/tailwindcss.min.js`；
2. 颜色全部使用注入的语义变量（`var(--foreground)`、`var(--muted-foreground)`、`var(--card)`、`var(--card-border)`、`var(--primary)`、`var(--success)`、`var(--warning)`、`var(--error)`、`var(--chart-1..6)`），不写死亮暗背景色，不在 `:root` 声明颜色兜底；
3. **内嵌高度守则**：打算在聊天里用 `<agent-embed>` 直接内嵌的卡片，总高度控制 **≤ 450px**，不写外层大边框卡片（`<body class="bg-transparent ... p-0 m-0">`），不加 `h-screen/100vh`，不用内部固定高度滚动框；需要多页签/宽表的面板，做成独立侧栏 Artifact。

### 模式 B：通用跨端单文件模式（macOS / Windows / 鸿蒙 / 手机通用）
当运行在 Claude Code、Cursor、Codex、本地脚本或导出分享给多终端时，生成**零外网依赖的单文件 `.html`**：
1. **零 CDN 原则**：所有 CSS、SVG 图标和 JS 全部内联在一个 `.html` 文件中，**严禁引入任何外部 JS/CSS/字体 CDN**（确保断网、国内网络、鸿蒙/手机浏览器、macOS Safari、Windows Edge 双击即开即用）。
2. **浅深色双主题自适应**：使用 `@media (prefers-color-scheme: dark)` 自动切换语义化 CSS 变量，并可附带一个右上角「浅/深切换」小按钮。
3. **全屏幅响应式布局**：按 `360px`（手机/鸿蒙窄屏）到桌面宽屏设计：
   - 外层容器 `max-width: 960px; margin: 0 auto; padding: 16px;`；
   - 卡片网格用 `grid-template-columns: repeat(auto-fit, minmax(260px, 1fr))`；
   - 宽表格外包 `overflow-x: auto`，正文字号不小于 `12px`，移动端无横向溢出错位。
4. **图文分离原则**：HTML 里把图、表、数字与交互做透；对话文字只保留 **2–4 句核心定论 + 核验抓手**，不要把 HTML 里的文字在回复里再原样抄一遍。

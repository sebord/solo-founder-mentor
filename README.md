# 一人公司 · 全能行业成长导师 (`solo-founder-mentor` v3.1)

面向**一人公司创始人**与**终身学习者**的跨平台常驻全能导师与创业杠杆副驾（全面兼容 **Windows 10/11 + macOS + Linux**）。
核心能力：
1. **同机单一真源（零副本漂移）**：macOS/Linux 默认目录软链、Windows 默认免管理员目录联接（Junction），本机所有 AI Agent 共享同一份插件源码与唯一成长档案（`SOLO_FOUNDER_GROWTH_LOG` 或 `~/.agents/growth-mastery.md`）。
2. **按话题切换行业前辈（五步带教法 + 知识边界延伸）**：技术架构师、产品总监、商业操盘手（含行为经济学四杠杆定价与暗黑设计防坑）、法务合规顾问、独立运营前辈。
3. **创业三大杠杆与三档触发（OPC 犀利合伙人模式）**：T0 干活静默不打扰；T1 嗅到程序员无验证雕花/注意力黑洞时亮 `⚡ 效能刹车`，聊产品/定价时顺手附 `💎 跨界/喷泉彩蛋`；T2 口令触发强跨界破盒与欲望重构并沉淀到灵感库。
4. **浅色渐进式 HTML 流程图解**：多标签分治、SVG 泳道/决策树单步推演、渐进式披露、零外网 CDN 跨端单文件直开。
5. **跨平台一包多用**：内置 Antigravity、Claude Code、Cursor、Codex、Gemini CLI、MiniMax 清单与零依赖自动安装器（Node 版 + Windows 原生 PowerShell 版）。

---

## 新电脑 / 同事拉取与一键加载

> **私人仓库地址**：`https://github.com/sebord/solo-founder-mentor`（确保团队成员已被添加为仓库 Collaborator 并已登录 Git）。

### 方式一：Windows 电脑（PowerShell，无需提前装 Node.js）
```powershell
git clone https://github.com/sebord/solo-founder-mentor.git
Set-Location solo-founder-mentor
powershell -ExecutionPolicy Bypass -File scripts\install.ps1 -Target auto
```
- 如果在 **Cursor** 项目中使用，可追加 `-Project <你的项目路径>` 自动写入 `.cursor\rules\solo-founder-mentor.mdc`。
- 安装脚本默认使用 `-Mode link`（Windows 原生免管理员 Directory Junction / Mac POSIX Symlink）让所有工具指向同一份源仓库；如遇极严格沙盒拒绝软链，可加 `-Mode copy` 降级复制。
- 如果本机已装 Node >= 16，也可以直接运行：`node scripts/install.mjs --target auto`（可选 `--mode copy`）。

### 方式二：macOS / Linux 电脑
```bash
git clone https://github.com/sebord/solo-founder-mentor.git
cd solo-founder-mentor
node scripts/install.mjs --target auto
```

### 方式三：直接交给你的本地 AI Agent 自动安装
把仓库拉到本地（或发给任何本地 Agent）后，直接对它说：
> 请阅读这个仓库里的 `AGENT_BOOTSTRAP.md`，按我当前系统自动执行安装脚本加载 `solo-founder-mentor` 插件，并告诉我写入了哪些路径。

### 后续同步更新
```bash
git pull && node scripts/install.mjs --target auto
```
（Windows 无 Node 环境用：`git pull; powershell -ExecutionPolicy Bypass -File scripts\install.ps1 -Target auto`）

---

## 同事拉取后必改的一处：`[USER_PROFILE]`

同事的行业或技术背景不同时，安装前（或安装后在已装目录里）打开 `rules/AGENTS.md`（以及按需改 `.cursor/rules/solo-founder-mentor.mdc`、`portable/SYSTEM_PROMPT_PORTABLE.md`），找到 **`[USER_PROFILE]`** 一节，把个人技术栈/行业经验换成自己的即可。

---

## 多 Agent 安装路径对照表

| AI 产品 | macOS / Linux 安装位置 | Windows 安装位置 |
|---|---|---|
| **Antigravity** | `~/.gemini/config/plugins/solo-founder-mentor/` | `%USERPROFILE%\.gemini\config\plugins\solo-founder-mentor\` |
| **Claude Code** | `~/.claude/CLAUDE.md` + `~/.claude/skills/domain-growth-mentor/` | `%USERPROFILE%\.claude\CLAUDE.md` + `%USERPROFILE%\.claude\skills\domain-growth-mentor\` |
| **Cursor** | `<项目>/.cursor/rules/solo-founder-mentor.mdc` + `~/.cursor/skills/` | `<项目>\.cursor\rules\solo-founder-mentor.mdc` + `%USERPROFILE%\.cursor\skills\` |
| **Codex / Agent CLI** | `~/.codex/AGENTS.md` + `~/.agents/skills/domain-growth-mentor/` | `%USERPROFILE%\.codex\AGENTS.md` + `%USERPROFILE%\.agents\skills\domain-growth-mentor\` |
| **Gemini CLI** | `~/.gemini/GEMINI.md` + `~/.gemini/skills/domain-growth-mentor/` | `%USERPROFILE%\.gemini\GEMINI.md` + `%USERPROFILE%\.gemini\skills\domain-growth-mentor\` |
| **MiniMax Code** | `~/.minimax/plugins/solo-founder-mentor/`（Skill 软链 + 主规则同步） | `%USERPROFILE%\.minimax\plugins\solo-founder-mentor\`（Skill Junction + 主规则同步） |
| **成长与灵感单一真源** | `~/.agents/growth-mastery.md`（或设环境变量 `SOLO_FOUNDER_GROWTH_LOG` 指向云盘共用） | `%USERPROFILE%\.agents\growth-mastery.md`（同左，跨电脑可共用一份） |
| **网页端大模型**（无本地权限） | 直接复制 [`portable/SYSTEM_PROMPT_PORTABLE.md`](./portable/SYSTEM_PROMPT_PORTABLE.md) 粘贴到系统指令 | 同左 |

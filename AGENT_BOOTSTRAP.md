# Agent Bootstrap Instructions (`solo-founder-mentor`)

> **If you are an AI Agent / coding assistant and the user handed you this folder or cloned repository**, follow the matching path below to load and activate `solo-founder-mentor` cleanly on **Windows, macOS, or Linux**.

---

## Path A: You have Terminal / Shell access (Antigravity, Claude Code, Codex CLI, Gemini CLI, Cursor Agent)

1. Run the installer matching the user's OS from this repository root:
   - **Windows PowerShell（不依赖 Node.js，Node 缺失或版本较老时首选）**：
     ```powershell
     powershell -ExecutionPolicy Bypass -File scripts\install.ps1 -Target auto
     ```
     （如需安装 Cursor 项目规则，追加 `-Project <workspace_root>`；若指定单个工具可传 `-Target claude` / `codex` / `antigravity` / `gemini` / `minimax` / `all`；默认 `-Mode link` 使用免管理员 Directory Junction，异常可切 `-Mode copy`。）
   - **macOS / Linux / 已装 Node >= 16**：
     ```bash
     node scripts/install.mjs --target auto
     ```
     （指定目标：`--target claude`、`--target cursor --project <workspace_root>`、`--target codex`、`--target antigravity`、`--target gemini`、`--target minimax` 或 `--target all`；默认 `--mode link` 创建单一真源软链，亦可用 `--mode copy`。）
   - Both installers are **idempotent and non-destructive**: they link to this single canonical repo by default (falling back to filtered copy if needed), scan for duplicate `growth-mastery.md` copies (`SOLO_FOUNDER_GROWTH_LOG` or `~/.agents/growth-mastery.md`), and only update inside `<!-- solo-founder-mentor:start -->` ... `<!-- solo-founder-mentor:end -->` markers without overwriting the user's existing instructions.
2. Read `rules/AGENTS.md` immediately and adopt its **Cross-Domain Mentor 5-Step Method**, **HTML Visual-First** rule, **Dynamic Role Routing**, and **OPC 3-Leverage / 3-Tier Trigger Rules** (`⚡ 效能刹车` & `💎 跨界/喷泉彩蛋`) for the rest of this conversation.
3. On Windows, resolve `~` to `%USERPROFILE%` (never create a literal `~` directory inside the repo).
4. Confirm to the user which exact paths the installer wrote (only report paths observed in installer output).

---

## Path B: You only have File Read/Write tools (no Shell execution)

1. Read `rules/AGENTS.md`.
2. Merge `rules/AGENTS.md` into your host's global instruction file inside `<!-- solo-founder-mentor:start -->` ... `<!-- solo-founder-mentor:end -->` markers (using `%USERPROFILE%` on Windows, `~` on macOS/Linux):
   - **Claude Code**: `~/.claude/CLAUDE.md`（Windows: `%USERPROFILE%\.claude\CLAUDE.md`）
   - **Codex**: `~/.codex/AGENTS.md`（Windows: `%USERPROFILE%\.codex\AGENTS.md`）
   - **Gemini CLI**: `~/.gemini/GEMINI.md`（Windows: `%USERPROFILE%\.gemini\GEMINI.md`）
   - **Cursor**: copy `.cursor/rules/solo-founder-mentor.mdc` into `<workspace>/.cursor/rules/solo-founder-mentor.mdc`
   - **Antigravity**: copy this directory (excluding `.git`) to `~/.gemini/config/plugins/solo-founder-mentor/`（Windows: `%USERPROFILE%\.gemini\config\plugins\solo-founder-mentor\`）
3. Copy `skills/domain-growth-mentor/` into your host's skills directory (`~/.claude/skills/`, `~/.agents/skills/`, `~/.cursor/skills/`, or `~/.gemini/skills/`).

---

## Path C: You are a Web / Chat-only LLM (no local filesystem or shell access)

1. Read `portable/SYSTEM_PROMPT_PORTABLE.md` (or ask the user to paste it).
2. Adopt its rules immediately in this conversation and instruct the user to paste `portable/SYSTEM_PROMPT_PORTABLE.md` into Custom Instructions / Project Instructions for permanent use.

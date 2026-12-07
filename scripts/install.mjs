#!/usr/bin/env node
/**
 * Cross-platform single-source installer for solo-founder-mentor (Windows / macOS / Linux, Node >= 16).
 * Defaults to `--mode link` (POSIX dir symlinks / Windows zero-admin Junctions) with `--mode copy` fallback.
 * Zero external dependencies; safe & idempotent (preserves existing user instructions).
 */
import {
  copyFileSync,
  existsSync,
  lstatSync,
  mkdirSync,
  readdirSync,
  readFileSync,
  realpathSync,
  rmdirSync,
  rmSync,
  symlinkSync,
  unlinkSync,
  writeFileSync,
} from "node:fs";
import { homedir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const PLUGIN_NAME = "solo-founder-mentor";
const PLUGIN_VERSION = "3.1.0";
const SKILL_NAME = "domain-growth-mentor";
const START_MARKER = "<!-- solo-founder-mentor:start -->";
const END_MARKER = "<!-- solo-founder-mentor:end -->";
const VALID_TARGETS = new Set([
  "auto",
  "antigravity",
  "claude",
  "cursor",
  "codex",
  "gemini",
  "minimax",
  "agents",
  "all",
]);
const VALID_MODES = new Set(["link", "copy"]);
const IGNORED_NAMES = new Set([".git", ".DS_Store", "Thumbs.db"]);

const PLUGIN_ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const SKILL_SRC = join(PLUGIN_ROOT, "skills", SKILL_NAME);
const RULES_SRC = join(PLUGIN_ROOT, "rules", "AGENTS.md");
const CURSOR_RULE_SRC = join(PLUGIN_ROOT, ".cursor", "rules", "solo-founder-mentor.mdc");

function parseArgs(argv) {
  let target = "auto";
  let mode = "link";
  let projectDir = null;
  let dryRun = false;
  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    if (arg === "--target" && argv[i + 1]) {
      target = argv[++i];
    } else if (arg.startsWith("--target=")) {
      target = arg.slice("--target=".length);
    } else if (arg === "--mode" && argv[i + 1]) {
      mode = argv[++i];
    } else if (arg.startsWith("--mode=")) {
      mode = arg.slice("--mode=".length);
    } else if (arg === "--project" && argv[i + 1]) {
      projectDir = resolve(argv[++i]);
    } else if (arg.startsWith("--project=")) {
      projectDir = resolve(arg.slice("--project=".length));
    } else if (arg === "--dry-run") {
      dryRun = true;
    } else if (arg === "--help" || arg === "-h") {
      console.log(
        "Usage: node scripts/install.mjs [--target auto|antigravity|claude|cursor|codex|gemini|minimax|agents|all] [--mode link|copy] [--project <dir>] [--dry-run]"
      );
      process.exit(0);
    }
  }
  if (!VALID_TARGETS.has(target)) {
    throw new Error(`Invalid --target '${target}'. Expected one of: ${[...VALID_TARGETS].join(", ")}`);
  }
  if (!VALID_MODES.has(mode)) {
    throw new Error(`Invalid --mode '${mode}'. Expected one of: ${[...VALID_MODES].join(", ")}`);
  }
  return { target, mode, projectDir, dryRun };
}

function normalizeForCompare(p) {
  return process.platform === "win32" ? p.toLowerCase() : p;
}

function isSymbolicLinkPath(p) {
  try {
    return lstatSync(p).isSymbolicLink();
  } catch {
    return false;
  }
}

function pathExistsOrBrokenLink(p) {
  try {
    lstatSync(p);
    return true;
  } catch {
    return false;
  }
}

function sameRawOrRealPath(a, b) {
  const absA = resolve(a);
  const absB = resolve(b);
  if (normalizeForCompare(absA) === normalizeForCompare(absB)) return true;
  if (existsSync(absA) && existsSync(absB)) {
    return normalizeForCompare(realpathSync(absA)) === normalizeForCompare(realpathSync(absB));
  }
  return false;
}

function removeExistingTargetSafe(dst) {
  if (!pathExistsOrBrokenLink(dst)) return;
  if (isSymbolicLinkPath(dst)) {
    // Only remove the link pointer itself; NEVER recurse into the link target!
    if (process.platform === "win32") {
      try {
        rmdirSync(dst);
        return;
      } catch {
        unlinkSync(dst);
        return;
      }
    }
    unlinkSync(dst);
    return;
  }
  rmSync(dst, { recursive: true, force: true, maxRetries: 5, retryDelay: 100 });
}

function copyTreeRecursive(src, dst) {
  mkdirSync(dst, { recursive: true });
  const entries = readdirSync(src, { withFileTypes: true });
  for (const entry of entries) {
    if (IGNORED_NAMES.has(entry.name)) continue;
    const srcPath = join(src, entry.name);
    const dstPath = join(dst, entry.name);
    if (entry.isDirectory()) {
      copyTreeRecursive(srcPath, dstPath);
    } else if (entry.isFile()) {
      copyFileSync(srcPath, dstPath);
    }
  }
}

function syncDirSafe(src, dst, mode, dryRun, actions) {
  if (!existsSync(src)) {
    throw new Error(`Missing source directory: ${src}`);
  }
  if (normalizeForCompare(resolve(src)) === normalizeForCompare(resolve(dst))) {
    actions.push({ type: "skip_in_place", path: dst });
    return;
  }
  if (mode === "link" && isSymbolicLinkPath(dst) && sameRawOrRealPath(src, dst)) {
    actions.push({ type: "already_linked", from: src, to: dst });
    return;
  }

  if (mode === "link") {
    if (!dryRun) {
      removeExistingTargetSafe(dst);
      mkdirSync(dirname(dst), { recursive: true });
      try {
        const linkType = process.platform === "win32" ? "junction" : "dir";
        symlinkSync(src, dst, linkType);
        actions.push({ type: "link_dir", link_type: linkType, from: src, to: dst });
        return;
      } catch (err) {
        copyTreeRecursive(src, dst);
        actions.push({
          type: "copy_dir_fallback",
          from: src,
          to: dst,
          reason: err.code || err.message,
        });
        return;
      }
    }
    actions.push({
      type: "link_dir",
      link_type: process.platform === "win32" ? "junction" : "dir",
      from: src,
      to: dst,
    });
    return;
  }

  if (!dryRun) {
    removeExistingTargetSafe(dst);
    copyTreeRecursive(src, dst);
  }
  actions.push({ type: "copy_dir", from: src, to: dst });
}

function copyFileSafe(src, dst, dryRun, actions) {
  if (!existsSync(src)) {
    throw new Error(`Missing source file: ${src}`);
  }
  if (sameRawOrRealPath(src, dst)) {
    actions.push({ type: "skip_in_place", path: dst });
    return;
  }
  if (!dryRun) {
    mkdirSync(dirname(dst), { recursive: true });
    copyFileSync(src, dst);
  }
  actions.push({ type: "copy_file", from: src, to: dst });
}

function upsertMarkedBlock(filePath, bodyText, dryRun, actions) {
  const cleanBody = bodyText.replace(/\r\n/g, "\n").trim();
  const block = `${START_MARKER}\n${cleanBody}\n${END_MARKER}\n`;
  let existing = "";
  let mode = "create";

  if (existsSync(filePath)) {
    existing = readFileSync(filePath, "utf8").replace(/\r\n/g, "\n");
    const startIdx = existing.indexOf(START_MARKER);
    const endIdx = existing.indexOf(END_MARKER);
    if (startIdx !== -1 && endIdx !== -1 && endIdx > startIdx) {
      const before = existing.slice(0, startIdx);
      const after = existing.slice(endIdx + END_MARKER.length).replace(/^\n/, "");
      const updated = `${before}${block}${after}`;
      mode = "update_block";
      if (!dryRun) {
        writeFileSync(filePath, updated, "utf8");
      }
      actions.push({ type: mode, path: filePath });
      return;
    }
    mode = "append_block";
    const sep = existing.length === 0 || existing.endsWith("\n\n") ? "" : existing.endsWith("\n") ? "\n" : "\n\n";
    if (!dryRun) {
      writeFileSync(filePath, `${existing}${sep}${block}`, "utf8");
    }
    actions.push({ type: mode, path: filePath });
    return;
  }

  if (!dryRun) {
    mkdirSync(dirname(filePath), { recursive: true });
    writeFileSync(filePath, block, "utf8");
  }
  actions.push({ type: mode, path: filePath });
}

function buildMinimaxMainSkill(rulesText) {
  const cleanRules = rulesText.replace(/\r\n/g, "\n").trim();
  return `---
name: solo-founder-mentor
description: 一人公司全能行业成长导师与创业杠杆副驾。涉及跨领域方案评估、架构/产品/商业/法律决策、定价心理学、效率刹车或跨界破盒时加载。
---

${cleanRules}

---

## MiniMax Code 适配说明（由 install.mjs 自动同步，上方规则与主仓一致）

- 上方规则来自 \`sebord/solo-founder-mentor\` v${PLUGIN_VERSION} 的 \`rules/AGENTS.md\`，原文保留。
- 第 4 节的 HTML 可视化：本环境没有 Antigravity 的 \`generative_ui\` 内嵌能力，统一走「其他本地 Agent」分支——需要图解时输出单文件、零外网依赖的 \`.html\`（内联 CSS / SVG / 原生 JS，默认柔和浅色主题 \`#f5f4f0\` / \`#ffffff\`），并把文件路径给用户。
- 需要深度拆解、教学型 HTML、跨界破盒或更新成长档案时，加载同一插件里的 \`domain-growth-mentor\` 技能。
- 成长与灵感档案单一真源优先读环境变量 \`SOLO_FOUNDER_GROWTH_LOG\`，否则固定使用 \`~/.agents/growth-mastery.md\`。
- 本技能为按需加载，不是每轮自动生效；要做到常驻需要另配 SessionStart Hook（当前未启用）。
`;
}

function syncMinimaxPlugin(minimaxRoot, rulesText, mode, dryRun, actions) {
  const mainSkillDst = join(minimaxRoot, "skills", PLUGIN_NAME, "SKILL.md");
  const subSkillDst = join(minimaxRoot, "skills", SKILL_NAME);
  syncDirSafe(SKILL_SRC, subSkillDst, mode, dryRun, actions);

  const mainSkillContent = buildMinimaxMainSkill(rulesText);
  if (!dryRun) {
    mkdirSync(dirname(mainSkillDst), { recursive: true });
    writeFileSync(mainSkillDst, mainSkillContent, "utf8");
  }
  actions.push({ type: "write_minimax_skill", path: mainSkillDst });

  const manifestPath = join(minimaxRoot, ".minimax-plugin", "plugin.json");
  if (existsSync(manifestPath)) {
    const manifest = JSON.parse(readFileSync(manifestPath, "utf8"));
    manifest.version = PLUGIN_VERSION;
    manifest.description =
      `面向一人公司创始人与终身学习者的跨领域导师与创业杠杆副驾：五步带教 + 跨界破盒与欲望跃迁 + 犀利效能刹车 + 行为经济学定价 + 浅色渐进流程图解 + 单一真源成长与灵感档案。由 sebord/solo-founder-mentor v${PLUGIN_VERSION} 同步。`;
    if (!dryRun) {
      writeFileSync(manifestPath, `${JSON.stringify(manifest, null, 2)}\n`, "utf8");
    }
    actions.push({ type: "update_minimax_manifest", path: manifestPath });
  }
}

function scanGrowthLogs(home) {
  const canonical = process.env.SOLO_FOUNDER_GROWTH_LOG || join(home, ".agents", "growth-mastery.md");
  const candidates = [
    join(home, ".agents", "tech-mastery.md"),
    join(home, ".claude", "growth-mastery.md"),
    join(home, ".codex", "growth-mastery.md"),
    join(home, ".cursor", "growth-mastery.md"),
    join(home, ".gemini", "growth-mastery.md"),
    join(home, ".minimax", "growth-mastery.md"),
  ];
  const duplicatesFound = candidates.filter(
    (p) => existsSync(p) && !sameRawOrRealPath(p, canonical)
  );
  return {
    canonical,
    exists: existsSync(canonical),
    duplicates_found: duplicatesFound,
  };
}

function detectTargets(home, projectDir) {
  const detected = [];
  if (existsSync(join(home, ".gemini", "config"))) detected.push("antigravity");
  if (existsSync(join(home, ".claude"))) detected.push("claude");
  if (existsSync(join(home, ".codex"))) detected.push("codex");
  if (existsSync(join(home, ".cursor")) || (projectDir && existsSync(join(projectDir, ".cursor")))) {
    detected.push("cursor");
  }
  if (existsSync(join(home, ".gemini"))) detected.push("gemini");
  if (existsSync(join(home, ".minimax"))) detected.push("minimax");
  if (!detected.includes("agents")) detected.push("agents");
  return detected;
}

function main() {
  const { target, mode, projectDir, dryRun } = parseArgs(process.argv.slice(2));
  const home = homedir();
  const rulesText = readFileSync(RULES_SRC, "utf8");
  const targets =
    target === "all"
      ? ["antigravity", "claude", "cursor", "codex", "gemini", "minimax", "agents"]
      : target === "auto"
        ? detectTargets(home, projectDir)
        : [target];

  const actions = [];
  const syncedPaths = new Set();
  const syncSkillOnce = (dst) => {
    const norm = normalizeForCompare(resolve(dst));
    if (syncedPaths.has(norm)) return;
    syncedPaths.add(norm);
    syncDirSafe(SKILL_SRC, dst, mode, dryRun, actions);
  };

  for (const t of targets) {
    if (t === "antigravity") {
      syncDirSafe(PLUGIN_ROOT, join(home, ".gemini", "config", "plugins", PLUGIN_NAME), mode, dryRun, actions);
    } else if (t === "claude") {
      syncSkillOnce(join(home, ".claude", "skills", SKILL_NAME));
      upsertMarkedBlock(join(home, ".claude", "CLAUDE.md"), rulesText, dryRun, actions);
    } else if (t === "codex") {
      syncSkillOnce(join(home, ".agents", "skills", SKILL_NAME));
      upsertMarkedBlock(join(home, ".codex", "AGENTS.md"), rulesText, dryRun, actions);
    } else if (t === "cursor") {
      syncSkillOnce(join(home, ".cursor", "skills", SKILL_NAME));
      if (projectDir) {
        copyFileSafe(
          CURSOR_RULE_SRC,
          join(projectDir, ".cursor", "rules", "solo-founder-mentor.mdc"),
          dryRun,
          actions
        );
      } else {
        actions.push({
          type: "note",
          message: "Cursor project rule skipped (pass --project <dir> to install .cursor/rules/solo-founder-mentor.mdc)",
        });
      }
    } else if (t === "gemini") {
      syncSkillOnce(join(home, ".gemini", "skills", SKILL_NAME));
      upsertMarkedBlock(join(home, ".gemini", "GEMINI.md"), rulesText, dryRun, actions);
    } else if (t === "minimax") {
      syncMinimaxPlugin(join(home, ".minimax", "plugins", PLUGIN_NAME), rulesText, mode, dryRun, actions);
    } else if (t === "agents") {
      syncSkillOnce(join(home, ".agents", "skills", SKILL_NAME));
    }
  }

  console.log(
    JSON.stringify(
      {
        plugin: PLUGIN_NAME,
        version: PLUGIN_VERSION,
        mode,
        canonical_source: PLUGIN_ROOT,
        platform: process.platform,
        dry_run: dryRun,
        targets,
        growth_log: scanGrowthLogs(home),
        actions,
      },
      null,
      2
    )
  );
}

main();

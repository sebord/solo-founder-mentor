#!/usr/bin/env node
/**
 * Cross-platform installer for solo-founder-mentor (Windows / macOS / Linux, Node >= 16).
 * Zero external dependencies; safe & idempotent (preserves existing user instructions).
 */
import {
  copyFileSync,
  existsSync,
  mkdirSync,
  readdirSync,
  readFileSync,
  realpathSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { homedir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const PLUGIN_NAME = "solo-founder-mentor";
const SKILL_NAME = "domain-growth-mentor";
const START_MARKER = "<!-- solo-founder-mentor:start -->";
const END_MARKER = "<!-- solo-founder-mentor:end -->";
const VALID_TARGETS = new Set(["auto", "antigravity", "claude", "cursor", "codex", "gemini", "agents", "all"]);
const IGNORED_NAMES = new Set([".git", ".DS_Store", "Thumbs.db"]);

const PLUGIN_ROOT = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const SKILL_SRC = join(PLUGIN_ROOT, "skills", SKILL_NAME);
const RULES_SRC = join(PLUGIN_ROOT, "rules", "AGENTS.md");
const CURSOR_RULE_SRC = join(PLUGIN_ROOT, ".cursor", "rules", "solo-founder-mentor.mdc");

function parseArgs(argv) {
  let target = "auto";
  let projectDir = null;
  let dryRun = false;
  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    if (arg === "--target" && argv[i + 1]) {
      target = argv[++i];
    } else if (arg.startsWith("--target=")) {
      target = arg.slice("--target=".length);
    } else if (arg === "--project" && argv[i + 1]) {
      projectDir = resolve(argv[++i]);
    } else if (arg.startsWith("--project=")) {
      projectDir = resolve(arg.slice("--project=".length));
    } else if (arg === "--dry-run") {
      dryRun = true;
    } else if (arg === "--help" || arg === "-h") {
      console.log(
        "Usage: node scripts/install.mjs [--target auto|antigravity|claude|cursor|codex|gemini|agents|all] [--project <dir>] [--dry-run]"
      );
      process.exit(0);
    }
  }
  if (!VALID_TARGETS.has(target)) {
    throw new Error(`Invalid --target '${target}'. Expected one of: ${[...VALID_TARGETS].join(", ")}`);
  }
  return { target, projectDir, dryRun };
}

function normalizeForCompare(p) {
  return process.platform === "win32" ? p.toLowerCase() : p;
}

function sameResolvedPath(a, b) {
  const absA = resolve(a);
  const absB = resolve(b);
  if (normalizeForCompare(absA) === normalizeForCompare(absB)) return true;
  if (existsSync(absA) && existsSync(absB)) {
    return normalizeForCompare(realpathSync(absA)) === normalizeForCompare(realpathSync(absB));
  }
  return false;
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

function copyDirSafe(src, dst, dryRun, actions) {
  if (!existsSync(src)) {
    throw new Error(`Missing source directory: ${src}`);
  }
  if (sameResolvedPath(src, dst)) {
    actions.push({ type: "skip_in_place", path: dst });
    return;
  }
  if (!dryRun) {
    mkdirSync(dirname(dst), { recursive: true });
    rmSync(dst, { recursive: true, force: true, maxRetries: 5, retryDelay: 100 });
    copyTreeRecursive(src, dst);
  }
  actions.push({ type: "copy_dir", from: src, to: dst });
}

function copyFileSafe(src, dst, dryRun, actions) {
  if (!existsSync(src)) {
    throw new Error(`Missing source file: ${src}`);
  }
  if (sameResolvedPath(src, dst)) {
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

function detectTargets(home, projectDir) {
  const detected = [];
  if (existsSync(join(home, ".gemini", "config"))) detected.push("antigravity");
  if (existsSync(join(home, ".claude"))) detected.push("claude");
  if (existsSync(join(home, ".codex"))) detected.push("codex");
  if (existsSync(join(home, ".cursor")) || (projectDir && existsSync(join(projectDir, ".cursor")))) {
    detected.push("cursor");
  }
  if (existsSync(join(home, ".gemini"))) detected.push("gemini");
  if (!detected.includes("agents")) detected.push("agents");
  return detected;
}

function main() {
  const { target, projectDir, dryRun } = parseArgs(process.argv.slice(2));
  const home = homedir();
  const rulesText = readFileSync(RULES_SRC, "utf8");
  const targets =
    target === "all"
      ? ["antigravity", "claude", "cursor", "codex", "gemini", "agents"]
      : target === "auto"
        ? detectTargets(home, projectDir)
        : [target];

  const actions = [];

  for (const t of targets) {
    if (t === "antigravity") {
      copyDirSafe(PLUGIN_ROOT, join(home, ".gemini", "config", "plugins", PLUGIN_NAME), dryRun, actions);
    } else if (t === "claude") {
      copyDirSafe(SKILL_SRC, join(home, ".claude", "skills", SKILL_NAME), dryRun, actions);
      upsertMarkedBlock(join(home, ".claude", "CLAUDE.md"), rulesText, dryRun, actions);
    } else if (t === "codex") {
      copyDirSafe(SKILL_SRC, join(home, ".agents", "skills", SKILL_NAME), dryRun, actions);
      upsertMarkedBlock(join(home, ".codex", "AGENTS.md"), rulesText, dryRun, actions);
    } else if (t === "cursor") {
      copyDirSafe(SKILL_SRC, join(home, ".cursor", "skills", SKILL_NAME), dryRun, actions);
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
      copyDirSafe(SKILL_SRC, join(home, ".gemini", "skills", SKILL_NAME), dryRun, actions);
      upsertMarkedBlock(join(home, ".gemini", "GEMINI.md"), rulesText, dryRun, actions);
    } else if (t === "agents") {
      copyDirSafe(SKILL_SRC, join(home, ".agents", "skills", SKILL_NAME), dryRun, actions);
    }
  }

  console.log(
    JSON.stringify(
      {
        plugin: PLUGIN_NAME,
        version: "2.1.0",
        platform: process.platform,
        dry_run: dryRun,
        targets,
        actions,
      },
      null,
      2
    )
  );
}

main();

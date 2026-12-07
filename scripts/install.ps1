<#
.SYNOPSIS
  Native Windows PowerShell 5.1 / 7+ single-source installer for solo-founder-mentor (Zero Node.js dependency).
  Defaults to -Mode link (zero-admin Windows Directory Junctions) with -Mode copy fallback.
  Pure ASCII script; all file reads/writes explicitly use UTF-8 without BOM.
#>
param(
  [ValidateSet("auto", "antigravity", "claude", "cursor", "codex", "gemini", "minimax", "agents", "all")]
  [string]$Target = "auto",
  [ValidateSet("link", "copy")]
  [string]$Mode = "link",
  [string]$Project = "",
  [switch]$DryRun
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$PluginName = "solo-founder-mentor"
$PluginVersion = "3.1.0"
$SkillName = "domain-growth-mentor"
$StartMarker = "<!-- solo-founder-mentor:start -->"
$EndMarker = "<!-- solo-founder-mentor:end -->"
$IgnoredNames = @(".git", ".DS_Store", "Thumbs.db")
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

$PluginRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot ".."))
$SkillSrc = Join-Path (Join-Path $PluginRoot "skills") $SkillName
$RulesSrc = Join-Path (Join-Path $PluginRoot "rules") "AGENTS.md"
$CursorRuleSrc = Join-Path (Join-Path (Join-Path $PluginRoot ".cursor") "rules") "solo-founder-mentor.mdc"

function Get-UserHome {
  if ($env:USERPROFILE -and (Test-Path -LiteralPath $env:USERPROFILE)) {
    return $env:USERPROFILE
  }
  return [Environment]::GetFolderPath("UserProfile")
}

function Test-SamePath {
  param([string]$PathA, [string]$PathB)
  $fullA = [System.IO.Path]::GetFullPath($PathA).TrimEnd('\', '/')
  $fullB = [System.IO.Path]::GetFullPath($PathB).TrimEnd('\', '/')
  return [string]::Equals($fullA, $fullB, [System.StringComparison]::OrdinalIgnoreCase)
}

function Test-IsReparsePoint {
  param([string]$Path)
  try {
    $item = Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    return (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0)
  } catch {
    return $false
  }
}

function Test-SameLinkTarget {
  param([string]$SourceDir, [string]$DestDir)
  if (-not (Test-IsReparsePoint -Path $DestDir)) {
    return $false
  }
  try {
    $item = Get-Item -LiteralPath $DestDir -Force -ErrorAction Stop
    $targetProp = $item.Target
    if ($targetProp) {
      $firstTarget = if ($targetProp -is [System.Array]) { $targetProp[0] } else { [string]$targetProp }
      return (Test-SamePath -PathA $SourceDir -PathB $firstTarget)
    }
  } catch {
    return $false
  }
  return $false
}

function Copy-TreeFiltered {
  param([string]$SourceDir, [string]$DestDir)
  if (-not (Test-Path -LiteralPath $DestDir)) {
    [void][System.IO.Directory]::CreateDirectory($DestDir)
  }
  $items = Get-ChildItem -LiteralPath $SourceDir -Force
  foreach ($item in $items) {
    if ($IgnoredNames -contains $item.Name) {
      continue
    }
    $destPath = Join-Path $DestDir $item.Name
    if ($item.PSIsContainer) {
      Copy-TreeFiltered -SourceDir $item.FullName -DestDir $destPath
    } else {
      [System.IO.File]::Copy($item.FullName, $destPath, $true)
    }
  }
}

function Remove-PathSafe {
  param([string]$DirPath)
  if (-not (Test-Path -LiteralPath $DirPath)) {
    return
  }
  if (Test-IsReparsePoint -Path $DirPath) {
    # Non-recursive delete removes ONLY the junction/symlink pointer, never its target!
    [System.IO.Directory]::Delete($DirPath, $false)
    return
  }
  for ($attempt = 1; $attempt -le 5; $attempt++) {
    try {
      [System.IO.Directory]::Delete($DirPath, $true)
      return
    } catch {
      if ($attempt -eq 5) {
        throw
      }
      Start-Sleep -Milliseconds 120
    }
  }
}

function Sync-DirSafe {
  param(
    [string]$SourceDir,
    [string]$DestDir,
    [string]$SyncMode,
    [bool]$IsDryRun,
    [System.Collections.ArrayList]$Actions
  )
  if (-not (Test-Path -LiteralPath $SourceDir)) {
    throw "Missing source directory: $SourceDir"
  }
  if (Test-SamePath -PathA $SourceDir -PathB $DestDir) {
    [void]$Actions.Add(@{ type = "skip_in_place"; path = $DestDir })
    return
  }
  if ($SyncMode -eq "link" -and (Test-SameLinkTarget -SourceDir $SourceDir -DestDir $DestDir)) {
    [void]$Actions.Add(@{ type = "already_linked"; from = $SourceDir; to = $DestDir })
    return
  }

  if ($SyncMode -eq "link") {
    if (-not $IsDryRun) {
      $parent = Split-Path -Parent $DestDir
      if ($parent -and -not (Test-Path -LiteralPath $parent)) {
        [void][System.IO.Directory]::CreateDirectory($parent)
      }
      Remove-PathSafe -DirPath $DestDir
      try {
        [void](New-Item -ItemType Junction -Path $DestDir -Target $SourceDir -Force)
        [void]$Actions.Add(@{ type = "link_dir"; link_type = "junction"; from = $SourceDir; to = $DestDir })
        return
      } catch {
        Copy-TreeFiltered -SourceDir $SourceDir -DestDir $DestDir
        [void]$Actions.Add(@{ type = "copy_dir_fallback"; from = $SourceDir; to = $DestDir; reason = $_.Exception.Message })
        return
      }
    }
    [void]$Actions.Add(@{ type = "link_dir"; link_type = "junction"; from = $SourceDir; to = $DestDir })
    return
  }

  if (-not $IsDryRun) {
    $parent = Split-Path -Parent $DestDir
    if ($parent -and -not (Test-Path -LiteralPath $parent)) {
      [void][System.IO.Directory]::CreateDirectory($parent)
    }
    Remove-PathSafe -DirPath $DestDir
    Copy-TreeFiltered -SourceDir $SourceDir -DestDir $DestDir
  }
  [void]$Actions.Add(@{ type = "copy_dir"; from = $SourceDir; to = $DestDir })
}

function Copy-FileSafe {
  param([string]$SourceFile, [string]$DestFile, [bool]$IsDryRun, [System.Collections.ArrayList]$Actions)
  if (-not (Test-Path -LiteralPath $SourceFile)) {
    throw "Missing source file: $SourceFile"
  }
  if (Test-SamePath -PathA $SourceFile -PathB $DestFile) {
    [void]$Actions.Add(@{ type = "skip_in_place"; path = $DestFile })
    return
  }
  if (-not $IsDryRun) {
    $parent = Split-Path -Parent $DestFile
    if ($parent -and -not (Test-Path -LiteralPath $parent)) {
      [void][System.IO.Directory]::CreateDirectory($parent)
    }
    [System.IO.File]::Copy($SourceFile, $DestFile, $true)
  }
  [void]$Actions.Add(@{ type = "copy_file"; from = $SourceFile; to = $DestFile })
}

function Upsert-MarkedBlock {
  param([string]$FilePath, [string]$BodyText, [bool]$IsDryRun, [System.Collections.ArrayList]$Actions)
  $cleanBody = ($BodyText -replace "`r`n", "`n").Trim()
  $block = "$StartMarker`n$cleanBody`n$EndMarker`n"

  if (Test-Path -LiteralPath $FilePath) {
    $existing = ([System.IO.File]::ReadAllText($FilePath, $Utf8NoBom)) -replace "`r`n", "`n"
    $startIdx = $existing.IndexOf($StartMarker)
    $endIdx = $existing.IndexOf($EndMarker)
    if ($startIdx -ge 0 -and $endIdx -gt $startIdx) {
      $before = $existing.Substring(0, $startIdx)
      $after = $existing.Substring($endIdx + $EndMarker.Length)
      if ($after.StartsWith("`n")) {
        $after = $after.Substring(1)
      }
      $updated = "$before$block$after"
      if (-not $IsDryRun) {
        [System.IO.File]::WriteAllText($FilePath, $updated, $Utf8NoBom)
      }
      [void]$Actions.Add(@{ type = "update_block"; path = $FilePath })
      return
    }
    $sep = if ($existing.Length -eq 0 -or $existing.EndsWith("`n`n")) { "" } elseif ($existing.EndsWith("`n")) { "`n" } else { "`n`n" }
    if (-not $IsDryRun) {
      [System.IO.File]::WriteAllText($FilePath, "$existing$sep$block", $Utf8NoBom)
    }
    [void]$Actions.Add(@{ type = "append_block"; path = $FilePath })
    return
  }

  if (-not $IsDryRun) {
    $parent = Split-Path -Parent $FilePath
    if ($parent -and -not (Test-Path -LiteralPath $parent)) {
      [void][System.IO.Directory]::CreateDirectory($parent)
    }
    [System.IO.File]::WriteAllText($FilePath, $block, $Utf8NoBom)
  }
  [void]$Actions.Add(@{ type = "create"; path = $FilePath })
}

function Sync-MinimaxPlugin {
  param(
    [string]$MinimaxRoot,
    [string]$RulesText,
    [string]$SyncMode,
    [bool]$IsDryRun,
    [System.Collections.ArrayList]$Actions
  )
  $subSkillDst = Join-Path (Join-Path $MinimaxRoot "skills") $SkillName
  Sync-DirSafe -SourceDir $SkillSrc -DestDir $subSkillDst -SyncMode $SyncMode -IsDryRun $IsDryRun -Actions $Actions

  $mainSkillDst = Join-Path (Join-Path (Join-Path $MinimaxRoot "skills") $PluginName) "SKILL.md"
  $descEsc = "\u4e00\u4eba\u516c\u53f8\u5168\u80fd\u884c\u4e1a\u6210\u957f\u5bfc\u5e08\u4e0e\u521b\u4e1a\u6760\u6746\u526f\u9a7e\u3002"
  $desc = [regex]::Unescape($descEsc)
  $cleanRules = ($RulesText -replace "`r`n", "`n").Trim()
  $content = "---`nname: solo-founder-mentor`ndescription: $desc`n---`n`n$cleanRules`n"
  if (-not $IsDryRun) {
    $parent = Split-Path -Parent $mainSkillDst
    if ($parent -and -not (Test-Path -LiteralPath $parent)) {
      [void][System.IO.Directory]::CreateDirectory($parent)
    }
    [System.IO.File]::WriteAllText($mainSkillDst, $content, $Utf8NoBom)
  }
  [void]$Actions.Add(@{ type = "write_minimax_skill"; path = $mainSkillDst })

  $manifestPath = Join-Path (Join-Path $MinimaxRoot ".minimax-plugin") "plugin.json"
  if (Test-Path -LiteralPath $manifestPath) {
    $manifest = ([System.IO.File]::ReadAllText($manifestPath, $Utf8NoBom)) | ConvertFrom-Json
    $manifest.version = $PluginVersion
    if (-not $IsDryRun) {
      [System.IO.File]::WriteAllText($manifestPath, ($manifest | ConvertTo-Json -Depth 5) + "`n", $Utf8NoBom)
    }
    [void]$Actions.Add(@{ type = "update_minimax_manifest"; path = $manifestPath })
  }
}

$HomeDir = Get-UserHome
$ProjectFull = if ($Project) { [System.IO.Path]::GetFullPath($Project) } else { "" }
$RulesText = [System.IO.File]::ReadAllText($RulesSrc, $Utf8NoBom)

$Targets = New-Object System.Collections.ArrayList
if ($Target -eq "all") {
  foreach ($t in @("antigravity", "claude", "cursor", "codex", "gemini", "minimax", "agents")) { [void]$Targets.Add($t) }
} elseif ($Target -eq "auto") {
  if (Test-Path -LiteralPath (Join-Path (Join-Path $HomeDir ".gemini") "config")) { [void]$Targets.Add("antigravity") }
  if (Test-Path -LiteralPath (Join-Path $HomeDir ".claude")) { [void]$Targets.Add("claude") }
  if (Test-Path -LiteralPath (Join-Path $HomeDir ".codex")) { [void]$Targets.Add("codex") }
  if ((Test-Path -LiteralPath (Join-Path $HomeDir ".cursor")) -or ($ProjectFull -and (Test-Path -LiteralPath (Join-Path $ProjectFull ".cursor")))) {
    [void]$Targets.Add("cursor")
  }
  if (Test-Path -LiteralPath (Join-Path $HomeDir ".gemini")) { [void]$Targets.Add("gemini") }
  if (Test-Path -LiteralPath (Join-Path $HomeDir ".minimax")) { [void]$Targets.Add("minimax") }
  [void]$Targets.Add("agents")
} else {
  [void]$Targets.Add($Target)
}

$Actions = New-Object System.Collections.ArrayList
$SyncedSkills = New-Object System.Collections.Generic.HashSet[string]([System.StringComparer]::OrdinalIgnoreCase)

foreach ($t in $Targets) {
  switch ($t) {
    "antigravity" {
      $dst = Join-Path (Join-Path (Join-Path (Join-Path $HomeDir ".gemini") "config") "plugins") $PluginName
      Sync-DirSafe -SourceDir $PluginRoot -DestDir $dst -SyncMode $Mode -IsDryRun ([bool]$DryRun) -Actions $Actions
    }
    "claude" {
      $skillDst = Join-Path (Join-Path (Join-Path $HomeDir ".claude") "skills") $SkillName
      if ($SyncedSkills.Add([System.IO.Path]::GetFullPath($skillDst))) {
        Sync-DirSafe -SourceDir $SkillSrc -DestDir $skillDst -SyncMode $Mode -IsDryRun ([bool]$DryRun) -Actions $Actions
      }
      Upsert-MarkedBlock -FilePath (Join-Path (Join-Path $HomeDir ".claude") "CLAUDE.md") -BodyText $RulesText -IsDryRun ([bool]$DryRun) -Actions $Actions
    }
    "codex" {
      $skillDst = Join-Path (Join-Path (Join-Path $HomeDir ".agents") "skills") $SkillName
      if ($SyncedSkills.Add([System.IO.Path]::GetFullPath($skillDst))) {
        Sync-DirSafe -SourceDir $SkillSrc -DestDir $skillDst -SyncMode $Mode -IsDryRun ([bool]$DryRun) -Actions $Actions
      }
      Upsert-MarkedBlock -FilePath (Join-Path (Join-Path $HomeDir ".codex") "AGENTS.md") -BodyText $RulesText -IsDryRun ([bool]$DryRun) -Actions $Actions
    }
    "cursor" {
      $skillDst = Join-Path (Join-Path (Join-Path $HomeDir ".cursor") "skills") $SkillName
      if ($SyncedSkills.Add([System.IO.Path]::GetFullPath($skillDst))) {
        Sync-DirSafe -SourceDir $SkillSrc -DestDir $skillDst -SyncMode $Mode -IsDryRun ([bool]$DryRun) -Actions $Actions
      }
      if ($ProjectFull) {
        $ruleDst = Join-Path (Join-Path (Join-Path $ProjectFull ".cursor") "rules") "solo-founder-mentor.mdc"
        Copy-FileSafe -SourceFile $CursorRuleSrc -DestFile $ruleDst -IsDryRun ([bool]$DryRun) -Actions $Actions
      } else {
        [void]$Actions.Add(@{ type = "note"; message = "Cursor project rule skipped (pass -Project <dir> to install .cursor\rules\solo-founder-mentor.mdc)" })
      }
    }
    "gemini" {
      $skillDst = Join-Path (Join-Path (Join-Path $HomeDir ".gemini") "skills") $SkillName
      if ($SyncedSkills.Add([System.IO.Path]::GetFullPath($skillDst))) {
        Sync-DirSafe -SourceDir $SkillSrc -DestDir $skillDst -SyncMode $Mode -IsDryRun ([bool]$DryRun) -Actions $Actions
      }
      Upsert-MarkedBlock -FilePath (Join-Path (Join-Path $HomeDir ".gemini") "GEMINI.md") -BodyText $RulesText -IsDryRun ([bool]$DryRun) -Actions $Actions
    }
    "minimax" {
      $minimaxRoot = Join-Path (Join-Path (Join-Path $HomeDir ".minimax") "plugins") $PluginName
      Sync-MinimaxPlugin -MinimaxRoot $minimaxRoot -RulesText $RulesText -SyncMode $Mode -IsDryRun ([bool]$DryRun) -Actions $Actions
    }
    "agents" {
      $skillDst = Join-Path (Join-Path (Join-Path $HomeDir ".agents") "skills") $SkillName
      if ($SyncedSkills.Add([System.IO.Path]::GetFullPath($skillDst))) {
        Sync-DirSafe -SourceDir $SkillSrc -DestDir $skillDst -SyncMode $Mode -IsDryRun ([bool]$DryRun) -Actions $Actions
      }
    }
  }
}

$CanonicalLog = if ($env:SOLO_FOUNDER_GROWTH_LOG) { $env:SOLO_FOUNDER_GROWTH_LOG } else { Join-Path (Join-Path $HomeDir ".agents") "growth-mastery.md" }
$DupLogs = @(
  (Join-Path (Join-Path $HomeDir ".agents") "tech-mastery.md"),
  (Join-Path (Join-Path $HomeDir ".claude") "growth-mastery.md"),
  (Join-Path (Join-Path $HomeDir ".codex") "growth-mastery.md"),
  (Join-Path (Join-Path $HomeDir ".cursor") "growth-mastery.md"),
  (Join-Path (Join-Path $HomeDir ".gemini") "growth-mastery.md"),
  (Join-Path (Join-Path $HomeDir ".minimax") "growth-mastery.md")
) | Where-Object { (Test-Path -LiteralPath $_) -and (-not (Test-SamePath -PathA $_ -PathB $CanonicalLog)) }

$Result = @{
  plugin = $PluginName
  version = $PluginVersion
  mode = $Mode
  canonical_source = $PluginRoot
  platform = "windows-powershell"
  dry_run = [bool]$DryRun
  targets = @($Targets)
  growth_log = @{
    canonical = $CanonicalLog
    exists = (Test-Path -LiteralPath $CanonicalLog)
    duplicates_found = @($DupLogs)
  }
  actions = @($Actions)
}

$Result | ConvertTo-Json -Depth 5

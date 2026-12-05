<#
.SYNOPSIS
  Native Windows PowerShell 5.1 / 7+ installer for solo-founder-mentor (Zero Node.js dependency).
  Pure ASCII script; all file reads/writes explicitly use UTF-8 without BOM.
#>
param(
  [ValidateSet("auto", "antigravity", "claude", "cursor", "codex", "gemini", "agents", "all")]
  [string]$Target = "auto",
  [string]$Project = "",
  [switch]$DryRun
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

$PluginName = "solo-founder-mentor"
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

function Remove-DirWithRetry {
  param([string]$DirPath)
  if (-not (Test-Path -LiteralPath $DirPath)) {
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

function Copy-DirSafe {
  param([string]$SourceDir, [string]$DestDir, [bool]$IsDryRun, [System.Collections.ArrayList]$Actions)
  if (-not (Test-Path -LiteralPath $SourceDir)) {
    throw "Missing source directory: $SourceDir"
  }
  if (Test-SamePath -PathA $SourceDir -PathB $DestDir) {
    [void]$Actions.Add(@{ type = "skip_in_place"; path = $DestDir })
    return
  }
  if (-not $IsDryRun) {
    $parent = Split-Path -Parent $DestDir
    if ($parent -and -not (Test-Path -LiteralPath $parent)) {
      [void][System.IO.Directory]::CreateDirectory($parent)
    }
    Remove-DirWithRetry -DirPath $DestDir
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

$HomeDir = Get-UserHome
$ProjectFull = if ($Project) { [System.IO.Path]::GetFullPath($Project) } else { "" }
$RulesText = [System.IO.File]::ReadAllText($RulesSrc, $Utf8NoBom)

$Targets = New-Object System.Collections.ArrayList
if ($Target -eq "all") {
  foreach ($t in @("antigravity", "claude", "cursor", "codex", "gemini", "agents")) { [void]$Targets.Add($t) }
} elseif ($Target -eq "auto") {
  if (Test-Path -LiteralPath (Join-Path (Join-Path $HomeDir ".gemini") "config")) { [void]$Targets.Add("antigravity") }
  if (Test-Path -LiteralPath (Join-Path $HomeDir ".claude")) { [void]$Targets.Add("claude") }
  if (Test-Path -LiteralPath (Join-Path $HomeDir ".codex")) { [void]$Targets.Add("codex") }
  if ((Test-Path -LiteralPath (Join-Path $HomeDir ".cursor")) -or ($ProjectFull -and (Test-Path -LiteralPath (Join-Path $ProjectFull ".cursor")))) {
    [void]$Targets.Add("cursor")
  }
  if (Test-Path -LiteralPath (Join-Path $HomeDir ".gemini")) { [void]$Targets.Add("gemini") }
  [void]$Targets.Add("agents")
} else {
  [void]$Targets.Add($Target)
}

$Actions = New-Object System.Collections.ArrayList
foreach ($t in $Targets) {
  switch ($t) {
    "antigravity" {
      $dst = Join-Path (Join-Path (Join-Path (Join-Path $HomeDir ".gemini") "config") "plugins") $PluginName
      Copy-DirSafe -SourceDir $PluginRoot -DestDir $dst -IsDryRun ([bool]$DryRun) -Actions $Actions
    }
    "claude" {
      $skillDst = Join-Path (Join-Path (Join-Path $HomeDir ".claude") "skills") $SkillName
      Copy-DirSafe -SourceDir $SkillSrc -DestDir $skillDst -IsDryRun ([bool]$DryRun) -Actions $Actions
      Upsert-MarkedBlock -FilePath (Join-Path (Join-Path $HomeDir ".claude") "CLAUDE.md") -BodyText $RulesText -IsDryRun ([bool]$DryRun) -Actions $Actions
    }
    "codex" {
      $skillDst = Join-Path (Join-Path (Join-Path $HomeDir ".agents") "skills") $SkillName
      Copy-DirSafe -SourceDir $SkillSrc -DestDir $skillDst -IsDryRun ([bool]$DryRun) -Actions $Actions
      Upsert-MarkedBlock -FilePath (Join-Path (Join-Path $HomeDir ".codex") "AGENTS.md") -BodyText $RulesText -IsDryRun ([bool]$DryRun) -Actions $Actions
    }
    "cursor" {
      $skillDst = Join-Path (Join-Path (Join-Path $HomeDir ".cursor") "skills") $SkillName
      Copy-DirSafe -SourceDir $SkillSrc -DestDir $skillDst -IsDryRun ([bool]$DryRun) -Actions $Actions
      if ($ProjectFull) {
        $ruleDst = Join-Path (Join-Path (Join-Path $ProjectFull ".cursor") "rules") "solo-founder-mentor.mdc"
        Copy-FileSafe -SourceFile $CursorRuleSrc -DestFile $ruleDst -IsDryRun ([bool]$DryRun) -Actions $Actions
      } else {
        [void]$Actions.Add(@{ type = "note"; message = "Cursor project rule skipped (pass -Project <dir> to install .cursor\\rules\\solo-founder-mentor.mdc)" })
      }
    }
    "gemini" {
      $skillDst = Join-Path (Join-Path (Join-Path $HomeDir ".gemini") "skills") $SkillName
      Copy-DirSafe -SourceDir $SkillSrc -DestDir $skillDst -IsDryRun ([bool]$DryRun) -Actions $Actions
      Upsert-MarkedBlock -FilePath (Join-Path (Join-Path $HomeDir ".gemini") "GEMINI.md") -BodyText $RulesText -IsDryRun ([bool]$DryRun) -Actions $Actions
    }
    "agents" {
      $skillDst = Join-Path (Join-Path (Join-Path $HomeDir ".agents") "skills") $SkillName
      Copy-DirSafe -SourceDir $SkillSrc -DestDir $skillDst -IsDryRun ([bool]$DryRun) -Actions $Actions
    }
  }
}

$Result = @{
  plugin = $PluginName
  version = "2.2.0"
  platform = "windows-powershell"
  dry_run = [bool]$DryRun
  targets = @($Targets)
  actions = @($Actions)
}

$Result | ConvertTo-Json -Depth 5

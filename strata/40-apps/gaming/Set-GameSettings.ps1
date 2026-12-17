<#
.SYNOPSIS
    Applies the low-latency game and OBS settings in settings.json to this PC.

.DESCRIPTION
    Each target in settings.json names a settings file (path tokens are resolved here), its
    format and the keys to set. Only the listed keys change. Text formats keep the rest of
    each file, its encoding and its line endings; JSON files (OBS) are written back as
    indented UTF-8, which OBS reads the same. A timestamped .bak copy is written next to each
    file before it changes. A target is skipped while its game (or OBS) is running, because
    games write their settings back on exit. Files that do not exist yet (game not installed
    or never started) are reported and skipped, except a whole-file target such as BF1's or
    BF6's user.cfg, which is created when its folder exists.
    Supports -WhatIf, which shows every key that would change.

.PARAMETER Only
    Target names to apply (see settings.json), for example obs-profile or bf1-profile.

.EXAMPLE
    .\Set-GameSettings.ps1 -WhatIf
    .\Set-GameSettings.ps1 -Only bf1-usercfg, bf1-profile
#>
#Requires -Version 7.0
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string[]]$Only,
    [string]$ConfigPath = (Join-Path $PSScriptRoot 'settings.json')
)

$ErrorActionPreference = 'Stop'
$config = Get-Content -Raw -LiteralPath $ConfigPath | ConvertFrom-Json -AsHashtable
$targets = $config.targets
if ($Only) {
    $unknown = $Only | Where-Object { $_ -notin $targets.name }
    if ($unknown) { throw "Unknown target(s): $($unknown -join ', '). Known: $($targets.name -join ', ')" }
    $targets = $targets | Where-Object { $_.name -in $Only }
}

# --- Path tokens -------------------------------------------------------------
function Get-IniValue([string]$Path, [string]$Section, [string]$Key) {
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    $in = $false
    foreach ($line in Get-Content -LiteralPath $Path) {
        if ($line -match '^\s*\[(.+)\]\s*$') { $in = $Matches[1] -eq $Section; continue }
        if ($in -and $line -match "^\s*$([regex]::Escape($Key))\s*=(.*)$") { return $Matches[1].Trim() }
    }
}

$obs = Join-Path $env:APPDATA 'obs-studio'
$obsIni = if (Test-Path (Join-Path $obs 'user.ini')) { Join-Path $obs 'user.ini' } else { Join-Path $obs 'global.ini' }
$profileDir = Get-IniValue $obsIni 'Basic' 'ProfileDir'
$sceneFile = Get-IniValue $obsIni 'Basic' 'SceneCollectionFile'
if ($sceneFile -and $sceneFile -notlike '*.json') { $sceneFile += '.json' }
$bf1 = foreach ($k in 'HKLM:\SOFTWARE\EA Games\Battlefield 1', 'HKLM:\SOFTWARE\WOW6432Node\EA Games\Battlefield 1') {
    $d = (Get-ItemProperty $k -ErrorAction SilentlyContinue).'Install Dir'
    if ($d) { $d.TrimEnd('\'); break }
}
$steam = (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue).SteamPath
$bf6 = if ($steam) {
    # Battlefield 6 is a Steam game: look for it in every Steam library folder
    $vdf = Join-Path $steam 'steamapps\libraryfolders.vdf'
    if (Test-Path -LiteralPath $vdf) {
        Select-String -LiteralPath $vdf -Pattern '"path"\s+"(.+)"' |
            ForEach-Object { Join-Path ($_.Matches[0].Groups[1].Value -replace '\\\\', '\') 'steamapps\common\Battlefield 6' } |
            Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
    }
}

$tokens = @{
    APPDATA      = $env:APPDATA
    LOCALAPPDATA = $env:LOCALAPPDATA
    DOCUMENTS    = [Environment]::GetFolderPath('MyDocuments')
    STEAM        = if ($steam) { $steam -replace '/', '\' }
    BF1          = $bf1
    BF6          = $bf6
    OBS_PROFILE  = if ($profileDir) { Join-Path $obs "basic\profiles\$profileDir" }
    OBS_SCENES   = if ($sceneFile) { Join-Path $obs "basic\scenes\$sceneFile" }
}

function Resolve-TargetPath([string]$Path, [switch]$AllowNew) {
    foreach ($t in [regex]::Matches($Path, '\{(\w+)\}')) {
        $v = $tokens[$t.Groups[1].Value]
        if (-not $v) { Write-Warning "  Cannot resolve {$($t.Groups[1].Value)} in $Path"; return }
        $Path = $Path.Replace($t.Value, $v)
    }
    if ($Path.Contains('*')) {
        $found = @(Get-Item -Path $Path -ErrorAction SilentlyContinue | Where-Object { -not $_.PSIsContainer })
        if (-not $found) { Write-Host "  [MISSING] $Path" }
        return $found.FullName
    }
    if (Test-Path -LiteralPath $Path) { return $Path }
    if ($AllowNew -and (Test-Path -LiteralPath (Split-Path $Path))) { return $Path }
    Write-Host "  [MISSING] $Path"
}

# --- Text files: keep encoding and line endings -------------------------------
function Read-Text([string]$Path) {
    $sr = [IO.StreamReader]::new($Path, [Text.UTF8Encoding]::new($false), $true)
    try { $text = $sr.ReadToEnd(); $enc = $sr.CurrentEncoding } finally { $sr.Dispose() }
    @{ Lines = [Collections.Generic.List[string]]($text -split '\r?\n'); Encoding = $enc; NewLine = if ($text.Contains("`r`n")) { "`r`n" } else { "`n" } }
}

function Set-TextSetting($Doc, [string]$Format, $Setting) {
    $lines = $Doc.Lines
    $key = [regex]::Escape($Setting.key)
    $value = [string]$Setting.value
    $from, $to = 0, $lines.Count
    if ($Format -eq 'ini') {
        $start = -1
        for ($i = 0; $i -lt $lines.Count; $i++) {
            if ($lines[$i] -match '^\s*\[(.+)\]\s*$') {
                if ($start -ge 0) { $to = $i; break }
                if ($Matches[1] -eq $Setting.section) { $start = $i }
            }
        }
        if ($start -lt 0) {
            # Section missing: add it at the end
            while ($lines.Count -and $lines[$lines.Count - 1] -eq '') { $lines.RemoveAt($lines.Count - 1) }
            $lines.AddRange([string[]]@('', "[$($Setting.section)]", "$($Setting.key)=$value", ''))
            return $null, $false
        }
        $from = $start + 1
    }
    $pattern, $make = switch ($Format) {
        'ini'   { "^(\s*$key\s*=)(.*)$", { param($m) "$($m.Groups[1].Value)$value" } }
        'space' { "^($key )(.*)$", { param($m) "$($m.Groups[1].Value)$value" } }
        'colon' { "^(${key}:)(.*)$", { param($m) "$($m.Groups[1].Value)$value" } }
        'kv'    { "^(\s*`"$key`"\s+`")([^`"]*)(`".*)$", { param($m) "$($m.Groups[1].Value)$value$($m.Groups[3].Value)" } }
        default { throw "Unknown format: $Format" }
    }
    $old = $null; $found = $false
    for ($i = $from; $i -lt $to; $i++) {
        $m = [regex]::Match($lines[$i], $pattern)
        if (-not $m.Success) { continue }
        $found = $true
        if ($null -eq $old) { $old = $m.Groups[2].Value.Trim() }
        $lines[$i] = & $make $m
    }
    if ($found) { return $old, $true }

    # Key missing: add it
    switch ($Format) {
        'ini' {
            $at = $to
            while ($at -gt $from -and $lines[$at - 1].Trim() -eq '') { $at-- }
            $lines.Insert($at, "$($Setting.key)=$value")
        }
        'kv' {
            $at = $lines.FindLastIndex([Predicate[string]] { param($l) $l -match '^\s*}\s*$' })
            if ($at -lt 0) { throw 'No closing } found in the KeyValues file' }
            $lines.Insert($at, "`t`"$($Setting.key)`"`t`t`"$value`"")
        }
        default {
            $at = $lines.Count
            if ($at -and $lines[$at - 1] -eq '') { $at-- }
            $sep = if ($Format -eq 'colon') { ':' } else { ' ' }
            $lines.Insert($at, "$($Setting.key)$sep$value")
        }
    }
    return $null, $false
}

function Format-Value($v) { if ($v -is [string]) { $v } else { $v | ConvertTo-Json -Compress } }

# --- Apply --------------------------------------------------------------------
$stamp = Get-Date -Format yyyyMMdd-HHmmss
foreach ($t in $targets) {
    Write-Host "$($t.title) [$($t.name)]"
    foreach ($p in $t.paths) {
        foreach ($path in @(Resolve-TargetPath $p -AllowNew:($t.format -eq 'file'))) {
            if (-not $path) { continue }
            $changes = [Collections.Generic.List[string]]::new()
            $write = $null
            $skip = $false

            switch ($t.format) {
                'file' {
                    $src = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot $t.source)
                    $doc = if (Test-Path -LiteralPath $path) { Read-Text $path }
                           else { @{ Lines = @(); Encoding = [Text.UTF8Encoding]::new($false); NewLine = "`r`n" } }
                    $cur = $doc.Lines -join "`n"
                    if ($cur -ne ($src -replace '\r\n', "`n")) {
                        $changes.Add("    whole file from $($t.source)")
                        $text = $src -replace '\r?\n', $doc.NewLine
                        $write = { [IO.File]::WriteAllText($path, $text, $doc.Encoding) }
                    }
                }
                { $_ -in 'json', 'obs-source' } {
                    $json = Get-Content -Raw -LiteralPath $path | ConvertFrom-Json -AsHashtable
                    $node = $json
                    if ($t.format -eq 'obs-source') {
                        $node = ($json.sources | Where-Object { $_.name -eq $t.source } | Select-Object -First 1)
                        if (-not $node) { Write-Warning "  Source '$($t.source)' not found in $path"; $skip = $true; break }
                        if ($null -eq $node.settings) { $node.settings = [ordered]@{} }
                        $node = $node.settings
                    }
                    foreach ($s in $t.settings) {
                        $old = if ($node.Contains($s.key)) { Format-Value $node[$s.key] } else { '(missing)' }
                        $new = Format-Value $s.value
                        if ($old -ne $new) { $changes.Add("    $($s.key): $old -> $new"); $node[$s.key] = $s.value }
                    }
                    if ($changes.Count) {
                        $out = $json | ConvertTo-Json -Depth 100
                        $write = { Set-Content -LiteralPath $path -Value $out -Encoding utf8NoBOM }
                    }
                }
                default {
                    $doc = Read-Text $path
                    foreach ($s in $t.settings) {
                        $old, $found = Set-TextSetting $doc $t.format $s
                        $label = if ($s.section) { "[$($s.section)] $($s.key)" } else { $s.key }
                        if (-not $found) { $changes.Add("    ${label}: (missing) -> $($s.value)") }
                        elseif ($old -ne [string]$s.value) { $changes.Add("    ${label}: $old -> $($s.value)") }
                    }
                    if ($changes.Count) {
                        $text = $doc.Lines -join $doc.NewLine
                        $write = { [IO.File]::WriteAllText($path, $text, $doc.Encoding) }
                    }
                }
            }

            if ($skip) { continue }
            if (-not $changes.Count) { Write-Host "  [SAME] $path"; continue }
            Write-Host "  [CHANGE] $path"
            $changes | ForEach-Object { Write-Host $_ }
            if ($PSCmdlet.ShouldProcess($path, "Set $($changes.Count) setting(s)")) {
                $running = Get-Process -Name $t.process -ErrorAction SilentlyContinue
                if ($running) { Write-Warning "  Skipped: close $($running[0].ProcessName) first; it writes its settings back on exit"; continue }
                if (Test-Path -LiteralPath $path) {
                    $bak = "$path.$stamp.bak"
                    Copy-Item -LiteralPath $path -Destination $bak
                    Write-Host "  [BACKUP] $bak"
                }
                & $write
                Write-Host "  [WRITE] $path"
            }
        }
    }
}

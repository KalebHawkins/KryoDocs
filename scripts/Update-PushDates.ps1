#Requires -Version 7
<#
.SYNOPSIS
  Sets `lastmod` in each project's front matter to its GitHub repo's last push time.
.DESCRIPTION
  Reads `repo: https://github.com/<owner>/<name>` from content/projects/*.md, asks GitHub for pushed_at with the gh CLI, and writes it as `lastmod`.
  The site sorts projects by lastmod, newest first. Projects without a repo are left alone.
  Run it before building:  ./scripts/Update-PushDates.ps1
#>
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$files = Get-ChildItem (Join-Path $root 'content/projects') -Recurse -Filter *.md |
  Where-Object Name -ne '_index.md'

foreach ($f in $files) {
  $text = [IO.File]::ReadAllText($f.FullName)
  $m = [regex]::Match($text, '(?m)^repo: https://github\.com/([^/\s]+/[^/\s]+?)(?:\.git)?/?\s*$')
  if (-not $m.Success) { continue }
  $pushed = gh api "repos/$($m.Groups[1].Value)" --jq .pushed_at 2>$null
  if ($LASTEXITCODE -ne 0 -or -not $pushed) { Write-Warning "$($m.Groups[1].Value): could not read pushed_at"; continue }
  $line = "lastmod: $pushed"
  if ($text -match '(?m)^lastmod: .*$') { $new = $text -replace '(?m)^lastmod: .*$', $line }
  else { $new = $text.Insert($m.Index + $m.Length, "`n$line") }
  if ($new -ne $text) { [IO.File]::WriteAllText($f.FullName, $new); "{0,-28} {1}" -f $f.BaseName, $pushed }
}

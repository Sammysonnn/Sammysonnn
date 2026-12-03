[CmdletBinding()]
param([string]$Root=(Resolve-Path (Join-Path $PSScriptRoot '..')).Path)
$ErrorActionPreference='Stop'
$source=Get-Content (Join-Path $Root 'agent\coder.ps1') -Raw
$launcher=Get-Content (Join-Path $Root 'Launch-Coder.cmd') -Raw
$metadata=Get-Content (Join-Path $Root 'release.json') -Raw | ConvertFrom-Json
$tokens=$null; $errors=$null
[System.Management.Automation.Language.Parser]::ParseFile((Join-Path $Root 'agent\coder.ps1'),[ref]$tokens,[ref]$errors) | Out-Null
if($errors.Count){throw 'FAIL: PowerShell parser reported syntax errors.'}
$checks=[ordered]@{
  'version metadata uses semantic version' = ($metadata.version -match '^\d+\.\d+\.\d+$')
  'release metadata and agent ports agree' = ($source -match ( '\$port\s*=\s*' + [string]$metadata.defaultPort))
  'agent binds only to loopback' = ($source.Contains("'127.0.0.1'"))
  'agent checks local model readiness' = ($source.Contains('/health'))
  'agent shuts down its owned server in finally' = ($source -match '(?s)finally\s*\{\s*if \(\$proc.*?Stop-Process -Id \$proc\.Id')
  'agent supports project authorization and review' = ($source.Contains('/project') -and $source.Contains('/propose') -and $source.Contains('/apply'))
  'agent supports tests and rollback' = ($source.Contains('/test') -and $source.Contains('/rollback'))
  'launcher starts the agent beside itself' = ($launcher.Contains('%~dp0agent\coder.ps1'))
  'offline chat uses localhost API' = ($source.Contains('$base/v1/chat/completions'))
}
foreach($name in $checks.Keys){$mark=if($checks[$name]){'PASS'}else{'FAIL'}; Write-Output "$mark $name"; if(!$checks[$name]){throw "Source check failed: $name"}}
Write-Output "All $($checks.Count) source checks passed."

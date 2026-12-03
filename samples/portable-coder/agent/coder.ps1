$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$server = Join-Path $root 'runtime\llama-server.exe'
$modelsDir = Join-Path $root 'models'
$port = 18974
$base = "http://127.0.0.1:$port"
$project = $null
$pending = $null
$proposalQueue = @()
$lastTestOutput = ''
$readOnly = $true
$messages = @(@{ role='system'; content='You are Portable Coder, a local, specialized coding assistant. Do not claim a file was modified or tests passed unless the tool confirmed it. Be concise and accurate.' })

function Say([string]$message, [string]$color='Cyan') { Write-Host $message -ForegroundColor $color }
function AuthorizedFile([string]$relative, [bool]$mustExist=$true) {
    if (!$project) { throw 'First authorize a project with /project FULL_PATH' }
    if ([string]::IsNullOrWhiteSpace($relative) -or [IO.Path]::IsPathRooted($relative)) { throw 'Provide a relative file path inside the project.' }
    $full = [IO.Path]::GetFullPath((Join-Path $project $relative))
    $prefix = $project.TrimEnd('\') + '\'
    if (!$full.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) { throw 'Path is outside the authorized project.' }
    if ($mustExist -and !(Test-Path -LiteralPath $full -PathType Leaf)) { throw 'File not found.' }
    # Do not traverse reparse points (junctions and symlinks) within project.
    $walk = $full
    while ($walk.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) {
        if (Test-Path -LiteralPath $walk) {
            $item = Get-Item -LiteralPath $walk -Force
            if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) { throw 'Symlinks/junctions are not supported.' }
        }
        $walk = Split-Path -Parent $walk
    }
    return $full
}
function ReadSource([string]$path) {
    $info = Get-Item -LiteralPath $path
    if ($info.Length -gt 12288) { throw 'For v0.3, files must be at most 12 KB to avoid truncated edits. Pick a smaller file.' }
    $bytes = [IO.File]::ReadAllBytes($path)
    if ($bytes -contains 0) { throw 'Binary files cannot be edited.' }
    return [IO.File]::ReadAllText($path, [Text.Encoding]::UTF8)
}
function Inference([string]$prompt, [int]$maxTokens=1536, [string]$phase='Generating') {
    $body = @{ model='local'; messages=@(@{role='system';content='You are an expert coding assistant. Follow the requested format precisely. Never invent test outcomes.'}, @{role='user';content=$prompt}); temperature=0.15; max_tokens=$maxTokens; stream=$false } | ConvertTo-Json -Depth 10 -Compress
    # Start-Job performs the blocking localhost call while the main UI displays a live heartbeat.
    $job = Start-Job -ScriptBlock {
        param($uri, $payload)
        try {
            $res = Invoke-RestMethod -Uri $uri -Method Post -ContentType 'application/json' -Body ([Text.Encoding]::UTF8.GetBytes($payload)) -TimeoutSec 600
            [pscustomobject]@{ ok=$true; content=[string]$res.choices[0].message.content; error='' }
        } catch { [pscustomobject]@{ ok=$false; content=''; error=$_.Exception.Message } }
    } -ArgumentList "$base/v1/chat/completions", $body
    try {
        $t = [Diagnostics.Stopwatch]::StartNew()
        while ($job.State -eq 'Running' -or $job.State -eq 'NotStarted') {
            Write-Host -NoNewline ("`r{0} locally ... {1}s   " -f $phase,[int]$t.Elapsed.TotalSeconds)
            Start-Sleep -Milliseconds 700
        }
        Write-Host "`rProcessing completed in $([int]$t.Elapsed.TotalSeconds)s.       "
        $answer = Receive-Job $job
        if (!$answer -or !$answer.ok) { throw "Local inference error: $($answer.error)" }
        if ([string]::IsNullOrWhiteSpace($answer.content)) { throw 'Model returned an empty response.' }
        return [string]$answer.content
    } finally { Remove-Job $job -Force -ErrorAction SilentlyContinue }
}
function NewProposal([string]$relative, [string]$instruction) {
    $full = AuthorizedFile $relative
    $extension = [IO.Path]::GetExtension($full).ToLowerInvariant()
    if (@('.py','.ps1','.js','.ts','.tsx','.jsx','.json','.html','.css','.md','.txt','.cs','.java','.cpp','.c','.h') -notcontains $extension) { throw 'Unsupported file type for v0.3.' }
    $original = ReadSource $full
    Say 'Inspecting authorized file...' 'DarkCyan'
    $prompt = @"
You are editing exactly one source file named: $relative
User request: $instruction
Existing file (between delimiters):
<<<SOURCE>>>
$original
<<<END_SOURCE>>>
Return ONLY the entire proposed NEW file contents in one fenced code block. No explanations outside the code block. Preserve unrelated behavior. Do not claim to have run tests.
"@
    Say 'Requesting a proposed replacement from the offline model...' 'Yellow'
    $response = Inference $prompt 3072 'Preparing proposal'
    $match = [regex]::Match($response, '(?s)^\s*```[^\r\n]*\r?\n(.*?)\r?\n```\s*$')
    if (!$match.Success) { throw 'Model output was not a single fenced replacement. No edits were made. Try a smaller file or a narrower request.' }
    $replacement = $match.Groups[1].Value + "`n"
    if ([string]::IsNullOrWhiteSpace($replacement)) { throw 'Empty replacement refused.' }
    if ($replacement.Length -gt 35000) { throw 'Replacement exceeds size limit.' }
    $script:pending = [pscustomobject]@{ Path=$full; Relative=$relative; Original=$original; OriginalHash=(Get-FileHash -LiteralPath $full -Algorithm SHA256).Hash; Proposed=$replacement }
    Say "Proposal ready for $relative (not written)." 'Green'
    $a = $original -split "`n"; $b = $replacement -split "`n"
    Say ("Original lines: {0}; proposed lines: {1}" -f $a.Count,$b.Count) 'Gray'
    Say 'Run /show to inspect the proposed replacement, /apply to confirm it, or /discard.' 'Cyan'
}
function TestProject {
    if (!$project) { throw 'Authorize a project using /project FULL_PATH first.' }
    $python = Get-Command python -ErrorAction SilentlyContinue
    if (!$python) { $python = Get-Command py -ErrorAction SilentlyContinue }
    if (!$python) { throw 'Python was not found on the host computer. This test mode requires Python.' }
    Say 'WARNING: Python tests execute project code on your host PC. This is NOT a sandbox.' 'Yellow'
    $confirm = Read-Host 'Type RUN to allow execution of project tests'
    if ($confirm -cne 'RUN') { Say 'Tests cancelled.' 'Yellow'; return }
    Say 'Running: python -m unittest discover (up to 60 seconds)...' 'Yellow'
    $process = New-Object System.Diagnostics.Process
    $process.StartInfo.FileName = $python.Source
    $process.StartInfo.Arguments = '-m unittest discover'
    $process.StartInfo.WorkingDirectory = $project
    $process.StartInfo.UseShellExecute = $false
    $process.StartInfo.CreateNoWindow = $true
    $process.StartInfo.RedirectStandardOutput = $true
    $process.StartInfo.RedirectStandardError = $true
    if (!$process.Start()) { throw 'Could not start the test process.' }
    $stdoutTask = $process.StandardOutput.ReadToEndAsync()
    $stderrTask = $process.StandardError.ReadToEndAsync()
    $done = $process.WaitForExit(60000)
    if (!$done) { $process.Kill(); $process.WaitForExit() }
    else { $process.WaitForExit() }
    $stdout = $stdoutTask.Result
    $stderr = $stderrTask.Result
    $exitLabel = if ($done) { [string]$process.ExitCode } else { 'TIMEOUT' }
    $script:lastTestOutput = ("Exit: {0}; Timed out: {1}`n{2}`n{3}" -f $exitLabel, (!$done),$stdout,$stderr)
    $display = $script:lastTestOutput
    if ($display.Length -gt 10000) { $display = $display.Substring(0,10000) + "`n[Output truncated]" }
    Write-Host $display
    Say 'Use /repair RELATIVE_FILE | description to draft a repair using these test results.' 'Cyan'
}

Say 'PORTABLE CODER v0.4.2 - USB OFFLINE CODING AGENT'
Say "USB root: $root" 'Gray'
if (!(Test-Path -LiteralPath $server -PathType Leaf)) { throw 'Missing runtime\llama-server.exe. Keep your existing v0.2 runtime.' }
$model = Get-ChildItem -LiteralPath $modelsDir -Filter '*.gguf' -File | Select-Object -First 1
if (!$model) { throw 'Missing models\*.gguf. Keep your existing v0.2 model.' }
try { $null = Invoke-WebRequest -Uri "$base/health" -UseBasicParsing -TimeoutSec 2; throw "Port $port is already occupied. Close any other Portable Coder instance." } catch { if ($_.Exception.Message -like 'Port *') { throw } }
# Keep the model local to USB and bind server to loopback only.
$arguments = @('-m', ('"' + $model.FullName + '"'), '--host','127.0.0.1','--port',"$port",'-c','4096','-ngl','0')
$proc = Start-Process -FilePath $server -ArgumentList $arguments -WorkingDirectory (Join-Path $root 'runtime') -PassThru -WindowStyle Hidden
try {
    $ready=$false
    Say 'Loading model from USB; checking readiness...' 'Yellow'
    for ($i=0;$i -lt 180;$i++) {
        if ($proc.HasExited) { throw "Server exited with code $($proc.ExitCode)." }
        try { $h = Invoke-RestMethod "$base/health" -TimeoutSec 2; if ($h.status -eq 'ok' -or $h.status -eq 'no slot available') { $ready=$true; break } } catch {}
        if ($i % 5 -eq 0) { Write-Host -NoNewline '.' }
        Start-Sleep -Seconds 1
    }
    Write-Host ''
    if (!$ready) { throw 'Model readiness timed out.' }
    Say 'Model ready. Inference is localhost-only. Internet is not required.' 'Green'
    Write-Host @'
Commands:
 /help                       List commands
 /project C:\path\to\repo     Authorize an existing project folder
 /inspect relative\file.py   Read a file (max 12 KB)
 /propose file.py | request   Draft a single-file replacement; DOES NOT WRITE
 /queue                      Stage pending proposal for batch review
 /showqueue                  Review every staged replacement
 /applyqueue                 Approve and apply staged files with backups
 /read-only on|off           Control whether file writes are allowed
 /repair file.py | request    Draft replacement using previous /test output
 /cycle file.py | request     Begin a supervised repair cycle (manual retries)
 /show                       Display pending replacement
 /apply                      Confirm a backup and apply pending replacement
 /discard                    Discard the pending proposal
 /test                       Confirm and run Python unittest discovery (NOT SANDBOXED)
 /rollback                   Restore the most recent backup made this session
 /clear                      Reset chat
 /exit                       Quit
 Any other input             Ask the local coding model a question
'@
    $lastBackup=$null
    $backupStack = New-Object System.Collections.ArrayList
    while ($true) {
        $line = Read-Host "`nCoder"
        if ([string]::IsNullOrWhiteSpace($line)) { continue }
        try {
            if ($line -eq '/exit') { break }
            elseif ($line -eq '/help') { Say 'See the command list above.' }
            elseif ($line -eq '/clear') { $messages=@($messages[0]); Say 'Chat cleared.' }
            elseif ($line -match '^/project\s+(.+)$') {
                $candidate = $Matches[1].Trim().Trim('"')
                if (!(Test-Path -LiteralPath $candidate -PathType Container)) { throw 'Folder does not exist.' }
                $candidate = (Resolve-Path -LiteralPath $candidate).Path.TrimEnd('\')
                if ($candidate -match '^[A-Za-z]:\\?$') { throw 'Choose a specific project folder, not an entire drive.' }
                if ($candidate.StartsWith($env:WINDIR,[StringComparison]::OrdinalIgnoreCase)) { throw 'System folders are not permitted.' }
                $project=$candidate; $pending=$null; $proposalQueue=@(); $lastBackup=$null; [void]$backupStack.Clear(); $lastTestOutput=''; $readOnly=$true
                Say "Authorized project for this session: $project" 'Green'
            }
            elseif ($line -match '^/inspect\s+(.+)$') { $p=AuthorizedFile $Matches[1].Trim(); $content=ReadSource $p; Write-Host $content }
            elseif ($line -match '^/(propose|repair)\s+(.+?)\s+\|\s+(.+)$') {
                $mode=$Matches[1]; $file=$Matches[2].Trim(); $instruction=$Matches[3].Trim()
                if ($mode -eq 'repair') {
                    if (!$lastTestOutput) { throw 'Run /test first to capture real test results.' }
                    $instruction += "`nActual latest test output:`n" + $lastTestOutput.Substring(0,[Math]::Min(5000,$lastTestOutput.Length))
                }
                NewProposal $file $instruction
            }
            elseif ($line -match '^/read-only\s+(on|off)$') {
                $readOnly = ($Matches[1] -eq 'on')
                Say ("Read-only mode: " + $(if($readOnly){'ON'}else{'OFF'})) 'Green'
            }
            elseif ($line -eq '/queue') {
                if (!$pending) { throw 'No pending proposal. Use /propose first.' }
                $proposalQueue = @($proposalQueue | Where-Object { $_.Path -ne $pending.Path }) + @($pending)
                Say "Staged $($pending.Relative). Queue: $($proposalQueue.Count) file(s); nothing written." 'Green'
                $pending=$null
            }
            elseif ($line -eq '/showqueue') {
                if (!$proposalQueue.Count) { throw 'Queue is empty.' }
                foreach ($entry in $proposalQueue) {
                    Say "== $($entry.Relative) ==" 'Yellow'
                    Write-Host $entry.Proposed
                }
            }
            elseif ($line -eq '/applyqueue') {
                if ($readOnly) { throw 'Read-only mode is ON. Use /read-only off first.' }
                if (!$proposalQueue.Count) { throw 'Queue is empty.' }
                $records = @($proposalQueue)
                # Validate every path and original hash BEFORE changing any file.
                foreach ($entry in $records) {
                    $authorized = AuthorizedFile $entry.Relative
                    if ($authorized -ne $entry.Path) { throw 'Authorized file path mismatch. Nothing applied.' }
                    $hash = (Get-FileHash -LiteralPath $entry.Path -Algorithm SHA256).Hash
                    if ($hash -ne $entry.OriginalHash) { throw "File changed: $($entry.Relative). Nothing applied." }
                }
                Say 'Queued files are shown below. Review before approving:' 'Yellow'
                foreach ($entry in $records) { Say ("FILE: " + $entry.Relative) 'Yellow'; Write-Host $entry.Proposed }
                if ((Read-Host 'Type APPLY-ALL to back up and replace all queued files') -cne 'APPLY-ALL') { Say 'Cancelled.'; continue }
                $backupDir = Join-Path $root 'backups'
                New-Item -ItemType Directory -Force -Path $backupDir | Out-Null
                $restoreItems=@()
                try {
                    # Prepare all backups before touching project files.
                    foreach ($entry in $records) {
                        $backup=Join-Path $backupDir (([guid]::NewGuid().ToString('N')) + '.bak')
                        Copy-Item -LiteralPath $entry.Path -Destination $backup -ErrorAction Stop
                        $restoreItems+= [pscustomobject]@{ From=$backup; To=$entry.Path }
                    }
                    foreach ($entry in $records) {
                        [IO.File]::WriteAllText($entry.Path,$entry.Proposed,(New-Object Text.UTF8Encoding($false)))
                    }
                } catch {
                    foreach ($item in $restoreItems) { Copy-Item -LiteralPath $item.From -Destination $item.To -Force -ErrorAction SilentlyContinue }
                    throw 'Batch apply failed; original files restored where possible. Inspect them before proceeding.'
                }
                [void]$backupStack.Add($restoreItems)
                $proposalQueue=@()
                Say "Applied $($records.Count) files. USB backups created." 'Green'
            }
            elseif ($line -eq '/show') {
                if (!$pending) { throw 'No pending proposal.' }
                Say "Proposed complete contents for $($pending.Relative):" 'Yellow'; Write-Host $pending.Proposed
            }
            elseif ($line -eq '/discard') { $pending=$null; Say 'Proposal discarded.' }
            elseif ($line -eq '/apply') {
                if ($readOnly) { throw 'Read-only mode is ON. Use /read-only off first.' }
                if (!$pending) { throw 'No pending proposal.' }
                $null = AuthorizedFile $pending.Relative
                $actual = (Get-FileHash -LiteralPath $pending.Path -Algorithm SHA256).Hash
                if ($actual -ne $pending.OriginalHash) { $pending=$null; throw 'The file changed after proposal creation. Proposal discarded.' }
                Say "WARNING: This will overwrite $($pending.Path) after creating a USB backup." 'Yellow'
                $confirm=Read-Host 'Type APPLY to confirm'
                if ($confirm -cne 'APPLY') { Say 'Cancelled.'; continue }
                $backupDir=Join-Path $root 'backups'
                New-Item -ItemType Directory -Force -Path $backupDir | Out-Null
                $backup=Join-Path $backupDir ((Get-Date -Format 'yyyyMMdd-HHmmss-fff') + '-' + [guid]::NewGuid().ToString('N') + '.bak')
                Copy-Item -LiteralPath $pending.Path -Destination $backup -ErrorAction Stop
                [IO.File]::WriteAllText($pending.Path,$pending.Proposed,(New-Object Text.UTF8Encoding($false)))
                $lastBackup=[pscustomobject]@{ From=$backup; To=$pending.Path }
                [void]$backupStack.Add(@($lastBackup))
                Say "Applied. Backup saved on USB at $backup" 'Green'
                $pending=$null
            }
            elseif ($line -eq '/rollback') {
                if ($readOnly) { throw 'Read-only mode is ON. Use /read-only off first.' }
                if ($backupStack.Count -eq 0) { throw 'No backups from this session.' }
                $restoreItems = @($backupStack[$backupStack.Count-1])
                foreach ($item in $restoreItems) {
                    if (!(Test-Path -LiteralPath $item.From -PathType Leaf)) { throw 'Missing backup file. No changes made.' }
                    if (!$project -or !$item.To.StartsWith($project.TrimEnd('\')+'\',[StringComparison]::OrdinalIgnoreCase)) { throw 'Project scope changed. Rollback refused.' }
                }
                Say "Restore $($restoreItems.Count) file(s) from USB backups? This overwrites current content." 'Yellow'
                if ((Read-Host 'Type RESTORE to confirm') -cne 'RESTORE') { Say 'Cancelled.'; continue }
                foreach ($item in $restoreItems) { Copy-Item -LiteralPath $item.From -Destination $item.To -Force }
                $backupStack.RemoveAt($backupStack.Count-1)
                Say 'Restored backup(s).' 'Green'; $lastBackup=$null; $pending=$null
            }
            elseif ($line -match '^/cycle\s+(.+?)\s+\|\s+(.+)$') {
                $target=$Matches[1].Trim(); $task=$Matches[2].Trim()
                Say 'Supervised cycle: propose a repair, review it, apply manually, then run /test.' 'Cyan'
                Say 'If /test fails, use /repair with the failure output. Up to two manual retry proposals recommended.' 'Gray'
                NewProposal $target $task
            }
            elseif ($line -eq '/test') { TestProject }
            elseif ($line.StartsWith('/')) { Say 'Unknown command. Use /help.' 'Yellow' }
            else {
                $history=@($messages) + @(@{role='user';content=$line})
                $prompt="User request: $line`nProvide a direct coding answer; no access to local project files is implied."
                $response=Inference $prompt 1536
                Write-Host "`n$response"
                $messages=$history + @(@{role='assistant';content=$response})
                if ($messages.Count -gt 13) { $messages=@($messages[0]) + @($messages | Select-Object -Last 12) }
            }
        } catch { Say "Error: $($_.Exception.Message)" 'Red' }
    }
} finally {
    if ($proc -and !$proc.HasExited) { Stop-Process -Id $proc.Id -Force -ErrorAction SilentlyContinue }
    Say 'Portable Coder stopped.' 'Gray'
}




# Signs a list of your own Roblox accounts in, one at a time, each in a private window of your own Chrome.
#   Drop a text file on "Add accounts.cmd", or copy the list and start it. See README.md.
# It fills in name and password; you press the button and do Roblox's checks. The sign-ins (cookies) end
# up on the clipboard and in "roblox cookies.txt" next to this script, a blank line between them.
# The list and the cookies stay on this PC. The window shows only names and line numbers.
# What it puts on the clipboard is kept out of the clipboard history and cleared at the end.
param([string]$File = '')

# One line: quotes around the name, the password or the whole line are dropped, the first , : ; or
# tab after the name separates them, the rest is the password as it is. A spreadsheet's export has
# "'name",pass and, for a password starting with = + - or @, "'-pass": its
# ' only marks text. Null: not an account.
function Read-AccountLine([string]$line) {
    $q = '''"' + [char]0x2018 + [char]0x2019 + [char]0x201C + [char]0x201D + '`'
    if ($line -notmatch "^\s*([$q]*)([A-Za-z0-9_]{3,20})([$q]*)[ ]*[,:;\t][ \t]*(.+?)\s*$") { return $null }
    $open = $Matches[1]; $name = $Matches[2]; $close = $Matches[3]; $pass = $Matches[4]
    if ($pass -match '^"(.+)"$') { $pass = $Matches[1] -replace '""', '"' -replace "^'(?=[=+@-])" }
    elseif ($pass -match "^'(.+)'$") { $pass = $Matches[1] }
    elseif ($open -and -not $close -and $pass.Length -gt 1 -and $pass.EndsWith($open.Substring(0, 1))) { $pass = $pass.Substring(0, $pass.Length - 1) }
    "${name}:$pass"
}

function Set-Secret([string]$text) {
    $d = New-Object Windows.Forms.DataObject
    $d.SetText($text)
    foreach ($f in 'CanIncludeInClipboardHistory', 'CanUploadToCloudClipboard') {
        $d.SetData($f, (New-Object IO.MemoryStream(, [byte[]](0, 0, 0, 0))))
    }
    $d.SetData('ExcludeClipboardContentFromMonitorProcessing', (New-Object IO.MemoryStream(, [byte[]](0, 0, 0, 0))))
    [Windows.Forms.Clipboard]::SetDataObject($d, $true, 10, 100)
}

# Chrome's program, installed for this user or for everyone; nothing when it is not installed.
function Find-Chrome {
    foreach ($root in 'HKCU:', 'HKLM:') {
        $exe = (Get-ItemProperty "$root\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe" -ErrorAction SilentlyContinue).'(default)'
        if ($exe -and (Test-Path $exe)) { return $exe }
    }
}

# Adds a cookie to the text file with a blank line after it, also after an edit that left no line end.
function Save-Cookie([string]$path, [string]$cookie) {
    $gap = if ((Test-Path $path) -and [IO.File]::ReadAllText($path) -match '[^\n]\z') { "`r`n`r`n" } else { '' }
    [IO.File]::AppendAllText($path, "$gap$cookie`r`n`r`n")
}

# One command to the page over Chrome's DevTools socket, and its answer.
function Invoke-Page($ws, [string]$method, $params = @{}) {
    $script:sent++
    $limit = New-Object Threading.CancellationTokenSource 15000
    $out = [Text.Encoding]::UTF8.GetBytes((ConvertTo-Json @{ id = $script:sent; method = $method; params = $params } -Compress -Depth 5))
    [void]$ws.SendAsync((New-Object ArraySegment[byte] (, $out)), 'Text', $true, $limit.Token).GetAwaiter().GetResult()
    $part = New-Object byte[] 65536
    do {
        $all = New-Object IO.MemoryStream
        do {
            $r = $ws.ReceiveAsync((New-Object ArraySegment[byte] (, $part)), $limit.Token).GetAwaiter().GetResult()
            if ($r.MessageType -eq 'Close') { throw 'window closed' }
            $all.Write($part, 0, $r.Count)
        } until ($r.EndOfMessage)
        $answer = [Text.Encoding]::UTF8.GetString($all.ToArray()) | ConvertFrom-Json
    } until ($answer.id -eq $script:sent)
    $answer.result
}

# The page's socket, as soon as Chrome is up; null after 20 s.
function Connect-Page([int]$port) {
    for ($i = 0; $i -lt 40; $i++) {
        try {
            $page = Invoke-RestMethod "http://127.0.0.1:$port/json/list" -TimeoutSec 2 | ForEach-Object { $_ } | Where-Object { $_.type -eq 'page' } | Select-Object -First 1
            if ($page) {
                $ws = New-Object Net.WebSockets.ClientWebSocket
                [void]$ws.ConnectAsync([Uri]$page.webSocketDebuggerUrl, [Threading.CancellationToken]::None).GetAwaiter().GetResult()
                return $ws
            }
        } catch { }
        Start-Sleep -Milliseconds 500
    }
}

# Text into a field as if pasted; false when the page has no such field or did not keep the text.
function Set-Field($ws, [string]$field, [string]$text) {
    $found = Invoke-Page $ws 'Runtime.evaluate' @{ expression = "(()=>{const e=document.querySelector('$field');if(!e)return false;e.focus();e.select();return true})()" }
    if (-not $found.result.value) { return $false }
    [void](Invoke-Page $ws 'Input.insertText' @{ text = $text })
    Start-Sleep -Milliseconds 300
    (Invoke-Page $ws 'Runtime.evaluate' @{ expression = "document.querySelector('$field')?.value.length" }).result.value -eq $text.Length
}

# Opens the window for one "name:pass" and waits until the account is signed in: its cookie, or null
# when the user closed the window or pressed S in this one (then $script:stop is set).
function Add-Account([string]$account, [int]$port, [string[]]$more = @()) {
    $name, $pass = $account -split ':', 2
    $profile_ = Join-Path $env:TEMP "add-accounts-$port-$([Guid]::NewGuid())"  # DevTools needs a profile of its own
    $p = Start-Process (Find-Chrome) (@('--incognito', "--user-data-dir=`"$profile_`"", "--remote-debugging-port=$port", '--no-first-run', '--no-default-browser-check', '--window-size=900,900') + $more + 'https://www.roblox.com/login') -PassThru
    try {
        $ws = Connect-Page $port
        if (-not $ws) { throw 'Chrome did not open' }
        $filled = $false
        for ($i = 0; $i -lt 40 -and -not $filled; $i++) {
            # Roblox shows one of two login pages ("Log In", "Sign in"), both with these fields, but the
            # fields are there before the page's script takes them over: text from before that does not count
            $ready = $i -ge 20 -or (Invoke-Page $ws 'Runtime.evaluate' @{ expression = "Object.keys(document.querySelector('#login-password')||{}).some(k=>k.startsWith('__react'))" }).result.value
            $filled = $ready -and (Set-Field $ws '#login-username' $name) -and (Set-Field $ws '#login-password' $pass)
            if (-not $filled) { Start-Sleep -Milliseconds 500 }
        }
        if (-not $filled) { Write-Host '  Could not fill in the page: type name and password yourself.' -ForegroundColor Yellow }
        while ($true) {
            $c = (Invoke-Page $ws 'Network.getCookies' @{ urls = @('https://www.roblox.com/') }).cookies | Where-Object { $_.name -eq '.ROBLOSECURITY' -and $_.value } | Select-Object -First 1
            if ($c) { try { [void](Invoke-Page $ws 'Browser.close') } catch { }; return $c.value }
            if (-not [Console]::IsInputRedirected -and [Console]::KeyAvailable -and [Console]::ReadKey($true).Key -eq 'S') { $script:stop = $true; [void](Invoke-Page $ws 'Browser.close') }
            Start-Sleep -Seconds 1
        }
    } catch {
        if (-not $p.HasExited -and $_.Exception.Message -eq 'Chrome did not open') { Write-Host '  Chrome did not open.' -ForegroundColor Yellow }
        return $null
    } finally {
        if ($ws) { $ws.Dispose() }
        if (-not $p.WaitForExit(5000)) { Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue }
        for ($i = 0; $i -lt 10 -and (Test-Path $profile_); $i++) { Remove-Item $profile_ -Recurse -Force -ErrorAction SilentlyContinue; Start-Sleep -Milliseconds 300 }
    }
}

if ($MyInvocation.InvocationName -eq '.') { return }  # the test loads only the functions

if (-not (Find-Chrome)) { Write-Host 'Google Chrome was not found. Install it, then start this again.' -ForegroundColor Yellow; return }
Add-Type -AssemblyName System.Windows.Forms
$text = if ($File) { [IO.File]::ReadAllText($File) } else { [Windows.Forms.Clipboard]::GetText() }
$good = New-Object Collections.Generic.List[string]
$seen = @{}; $bad = @(); $double = 0; $n = 0
foreach ($line in ($text -split '\r?\n')) {
    $n++
    if (-not $line.Trim()) { continue }
    $c = Read-AccountLine $line
    if (-not $c) { $bad += $n; continue }
    $name = $c.Substring(0, $c.IndexOf(':'))
    if ($seen[$name]) { $double++; continue }
    $seen[$name] = $true
    $good.Add($c)
}
if ($bad) { Write-Host "Not read as name,pass: line $($bad -join ', ')" -ForegroundColor Yellow }
if ($double) { Write-Host "$double listed twice: taken once" }
if (-not $good.Count) {
    Write-Host 'No accounts found. Copy your list (one name,pass per line) and start this again, or drop a text file on it.' -ForegroundColor Yellow
    return
}

Write-Host "$($good.Count) accounts, one window each. Press Log In (or Sign in) and do any check Roblox shows."
Write-Host "To skip an account, close its window. To stop, press S in this window.`n"
$text = Join-Path $PSScriptRoot 'roblox cookies.txt'  # not the desktop: OneDrive often syncs that
Write-Host "Each sign-in is also added to $text`n"
$stop = $false
$cookies = @(); $missed = @(); $n = 0
foreach ($c in $good) {
    $n++; $name = $c.Substring(0, $c.IndexOf(':'))
    Write-Host "$n of $($good.Count): $name"
    $free = New-Object Net.Sockets.TcpListener ([Net.IPAddress]::Loopback, 0); $free.Start(); $port = $free.LocalEndpoint.Port; $free.Stop()
    $cookie = Add-Account $c $port
    if ($cookie) {
        $cookies += $cookie
        try { Save-Cookie $text $cookie } catch { Write-Host '  Could not write the text file (open elsewhere?). This cookie is on the clipboard only.' -ForegroundColor Yellow }
        Set-Secret ($cookies -join "`n`n")
        Write-Host "  signed in. Cookies so far: $($cookies.Count)" -ForegroundColor Green
    }
    elseif ($stop) { break }
    else { $missed += $name; Write-Host '  skipped' -ForegroundColor Yellow }
}
if ($stop) { Write-Host "`nStopped. Next time start your list at $name." -ForegroundColor Yellow }
if ($missed) { Write-Host "`nNot signed in: $($missed -join ', ')" -ForegroundColor Yellow }
if (-not $cookies) { return }
Write-Host "`n$($cookies.Count) sign-ins are copied, all in one paste, and in the text file. Each one opens its account: paste them only into a program you trust, never send them to anyone." -ForegroundColor Green
[void](Read-Host 'Press Enter when they are pasted: the clipboard is cleared. Delete the text file yourself')
if (([Windows.Forms.Clipboard]::GetText() -replace '\r') -eq ($cookies -join "`n`n")) { [Windows.Forms.Clipboard]::Clear() }

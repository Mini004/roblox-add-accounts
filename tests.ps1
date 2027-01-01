# powershell -NoProfile -ExecutionPolicy Bypass -File tests.ps1 [-Live]   (made-up accounts)
# -Live: also Roblox's real login page in a Chrome without a window. Nothing is sent: the sign-in is a cookie this test puts there.
param([switch]$Live)
. (Join-Path $PSScriptRoot 'add-accounts.ps1')
$c = [char]0x201C; $d = [char]0x201D
$cases = @(
    @("'Acc_1`",pw1", 'Acc_1:pw1'), @('Acc_1,pw1', 'Acc_1:pw1'), @('  "Acc_1" , pw1  ', 'Acc_1:pw1'),
    @("'Acc_1','p w,1'", 'Acc_1:p w,1'), @('"Acc_1,pw1"', 'Acc_1:pw1'), @("${c}Acc_1${d},pw1", 'Acc_1:pw1'),
    @('Acc_1:pw:1', 'Acc_1:pw:1'), @("Acc_1`tpw1", 'Acc_1:pw1'),
    @('Acc_1,a,b:c"d''', 'Acc_1:a,b:c"d'''), @('Acc_1,"', 'Acc_1:"'), @("'Acc_1`",pw1'", "Acc_1:pw1'"),
    @('"''Acc_1",!k4%T$w&#7', 'Acc_1:!k4%T$w&#7'), @('"''Acc_1",3@m8*^%*Dz!q~_-t', 'Acc_1:3@m8*^%*Dz!q~_-t'),
    @('"''Acc_1","''-2c*d*"', 'Acc_1:-2c*d*'), @('"Acc_1","''pw"', "Acc_1:'pw"), @('"Acc_1","p""w,1"', 'Acc_1:p"w,1'), @('"''Acc_1,pw1"', 'Acc_1:pw1'),
    @('Acc_1', $null), @('Acc_1,', $null), @('no name here', $null), @('ab,pw', $null), @('twenty_one_characters,pw', $null)
)
$bad = 0
foreach ($x in $cases) { $r = Read-AccountLine $x[0]; if ($r -cne $x[1]) { $bad++; "FAIL $($x[0]) -> $r, expected $($x[1])" } }
"$($cases.Count - $bad) of $($cases.Count) pass"
$f = [IO.Path]::GetTempFileName()
Save-Cookie $f 'one'; $first = [IO.File]::ReadAllText($f); [IO.File]::WriteAllText($f, "one`ntwo"); Save-Cookie $f 'three'; Save-Cookie $f 'four'
if ($first -ne "one`r`n`r`n" -or ([IO.File]::ReadAllLines($f) -join '|') -ne 'one|two||three||four|') { $bad++; 'FAIL text file' } else { 'text file ok' }
Remove-Item $f
if ($Live) {
    $lib = (Resolve-Path (Join-Path $PSScriptRoot 'add-accounts.ps1')).Path
    $job = Start-Job -ArgumentList $lib {
        param($lib) . $lib
        $ws = Connect-Page 9555
        for ($i = 0; $i -lt 60; $i++) {
            $v = (Invoke-Page $ws 'Runtime.evaluate' @{ expression = "['#login-username','#login-password'].map(q=>document.querySelector(q)?.value).join('|')" }).result.value
            if ($v -eq 'Acc_1|p"w:$1') { break }; Start-Sleep -Milliseconds 300
        }
        [void](Invoke-Page $ws 'Network.setCookie' @{ name = '.ROBLOSECURITY'; value = 'made-up'; domain = '.roblox.com'; path = '/'; secure = $true; httpOnly = $true })
        $v
    }
    $got = Add-Account 'Acc_1:p"w:$1' 9555 @('--headless=new'); $v = Receive-Job $job -Wait -AutoRemoveJob
    $left = @(Get-ChildItem $env:TEMP -Filter 'add-accounts-9555-*').Count
    if ($got -ne 'made-up' -or $v -ne 'Acc_1|p"w:$1' -or $left) { $bad++; "FAIL live: cookie '$got', fields '$v', profiles left $left" } else { 'live ok: page filled in, sign-in read, profile deleted' }
}
exit $bad

<#
  End-to-end snap test for FC1 with the real mouse (the game reads the actual pointer
  position, so synthetic events can't build rods).
    1. run  launcher/test-shell.sh fc1 settingsui   once (compiles + stages build/test/fc1)
    2. powershell -File launcher/test-drive.ps1 -Scenario snap1   (and snap2)
  The test app writes ready.txt with stage coordinates; this script maps them to the screen,
  draws two rods, and writes done.txt. It only clicks while the test window is in front and
  only inside it, and puts the cursor back afterwards.
#>
param([Parameter(Mandatory = $true)][string]$Scenario)
$ErrorActionPreference = 'Stop'
Add-Type @"
using System; using System.Runtime.InteropServices;
public class M {
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern bool GetCursorPos(out POINT p);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, IntPtr e);
  [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern bool GetClientRect(IntPtr h, out RECT r);
  [DllImport("user32.dll")] public static extern bool ClientToScreen(IntPtr h, ref POINT p);
  [StructLayout(LayoutKind.Sequential)] public struct POINT { public int X, Y; }
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
}
"@
$Root = Split-Path -Parent $PSScriptRoot
$T = Join-Path $Root 'build\test\fc1'
$Out = Join-Path $T "out\$Scenario"
if (Test-Path $Out) { Remove-Item -Recurse -Force $Out }

$adl = Join-Path $Root 'tools\AIRSDK\bin\adl.exe'
# AIR apps are single-instance: a leftover test run would swallow this launch.
Get-Process adl -ErrorAction SilentlyContinue | Where-Object { $_.Path -eq $adl } | Stop-Process -Force
$p = Start-Process -FilePath $adl -WorkingDirectory $T -PassThru -ArgumentList @('test-app.xml', 'stage', '--', '--selftest', "`"$($Out -replace '\\','/')`"", $Scenario)

function Wait-File($name, $seconds) {
    $f = Join-Path $Out $name
    for ($i = 0; $i -lt $seconds * 5; $i++) { if (Test-Path $f) { return $true }; Start-Sleep -Milliseconds 200 }
    return $false
}

$saved = New-Object M+POINT; [M]::GetCursorPos([ref]$saved) | Out-Null
try {
    if (-not (Wait-File 'ready.txt' 60)) { throw "test app never became ready" }
    $plan = (Get-Content (Join-Path $Out 'ready.txt') -Raw).Trim().Split(' ') | ForEach-Object { [double]$_ }
    $p.Refresh(); $h = $p.MainWindowHandle
    [M]::SetForegroundWindow($h) | Out-Null; Start-Sleep -Milliseconds 300
    $r = New-Object M+RECT; [M]::GetClientRect($h, [ref]$r) | Out-Null
    $o = New-Object M+POINT; [M]::ClientToScreen($h, [ref]$o) | Out-Null
    $cw = $r.R - $r.L; $ch = $r.B - $r.T
    $scale = [Math]::Min($cw / 1136, $ch / 640)
    $ox = $o.X + ($cw - 1136 * $scale) / 2; $oy = $o.Y + ($ch - 640 * $scale) / 2
    "client ${cw}x${ch} scale $([Math]::Round($scale,3))"

    function To-Screen($sx, $sy) { return @([int]($ox + $sx * $scale), [int]($oy + $sy * $scale)) }
    function Ensure-Front { if ([M]::GetForegroundWindow() -ne $h) { throw "test window is not in front; aborting before clicking" } }
    function Set-Cursor($sx, $sy) { $s = To-Screen $sx $sy; [M]::SetCursorPos($s[0], $s[1]) | Out-Null; Start-Sleep -Milliseconds 20 }
    function Invoke-Drag($x1, $y1, $x2, $y2, $midHook) {
        Set-Cursor $x1 $y1; Start-Sleep -Milliseconds 100; Ensure-Front
        [M]::mouse_event(0x02, 0, 0, 0, [IntPtr]::Zero)
        for ($i = 1; $i -le 20; $i++) {
            Set-Cursor ($x1 + ($x2 - $x1) * $i / 20) ($y1 + ($y2 - $y1) * $i / 20)
            if ($i -eq 12 -and $midHook) { & $midHook }
        }
        Start-Sleep -Milliseconds 100
        [M]::mouse_event(0x04, 0, 0, 0, [IntPtr]::Zero)
        Start-Sleep -Milliseconds 400
    }
    Invoke-Drag $plan[0] $plan[1] $plan[2] $plan[3] $null
    Invoke-Drag $plan[4] $plan[5] $plan[6] $plan[7] {
        Set-Content (Join-Path $Out 'mid.txt') '1'
        Wait-File 'mid-ack.txt' 5 | Out-Null
    }
    Set-Content (Join-Path $Out 'done.txt') '1'
} finally {
    [M]::mouse_event(0x04, 0, 0, 0, [IntPtr]::Zero)   # never leave the button held
    [M]::SetCursorPos($saved.X, $saved.Y) | Out-Null
}
$p.WaitForExit(60000) | Out-Null
Get-Content (Join-Path $Out 'result.txt')

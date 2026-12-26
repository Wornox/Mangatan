param([string] $App, [string] $Shots = "$env:RUNNER_TEMP\shots")
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Drawing, System.Windows.Forms
Add-Type @'
using System; using System.Runtime.InteropServices;
public static class M {
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint x, uint y, uint d, UIntPtr e);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] static extern bool SystemParametersInfo(uint a, uint b, IntPtr c, uint d);
  [DllImport("user32.dll")] static extern IntPtr FindWindowEx(IntPtr p, IntPtr a, string c, string t);
  [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  // Flutter only describes its widgets once a screen reader asks for them.
  public static void ReadScreen(IntPtr top) {
    SystemParametersInfo(0x47, 1, IntPtr.Zero, 2);
    IntPtr view = FindWindowEx(top, IntPtr.Zero, null, null);
    SendMessage(view, 0x3D, IntPtr.Zero, new IntPtr(-4));
    SendMessage(view, 0x3D, IntPtr.Zero, new IntPtr(-25));
  }
}
'@
[M]::SetProcessDPIAware() | Out-Null
New-Item -ItemType Directory -Force $Shots | Out-Null
$ui = [System.Windows.Automation.AutomationElement]
$profileDir = "$env:LOCALAPPDATA\MangatanPreview\profile"
function Shot([string] $Name) {
  $size = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
  $image = [System.Drawing.Bitmap]::new($size.Width, $size.Height)
  $draw = [System.Drawing.Graphics]::FromImage($image)
  $draw.CopyFromScreen(0, 0, 0, 0, $image.Size)
  $image.Save("$Shots\$Name.png")
  $small = [System.Drawing.Bitmap]::new($image, 800, [int](800 * $size.Height / $size.Width))
  $stream = [System.IO.MemoryStream]::new(); $small.Save($stream, [System.Drawing.Imaging.ImageFormat]::Jpeg)
  Write-Host "SHOT $Name $([Convert]::ToBase64String($stream.ToArray()))"
  $draw.Dispose(); $image.Dispose()
}
function Check([string] $What, $Ok) { if (-not $Ok) { Shot 'failed'; throw "Wrong: $What" }; Write-Host "ok: $What" }
function Wait-For([string] $What, [int] $Seconds, [scriptblock] $Test) {
  $end = (Get-Date).AddSeconds($Seconds)
  while ((Get-Date) -lt $end) { $f = & $Test; if ($f) { return $f }; Start-Sleep -Milliseconds 500 }
  Shot 'failed'
  $script:window.FindAll('Descendants', [System.Windows.Automation.Condition]::TrueCondition) | % { Write-Host "ui: $($_.Current.Name)" }
  throw "Timed out: $What"
}
function Window($Process) {
  Wait-For 'window' 60 {
    $Process.Refresh()
    if ($Process.MainWindowHandle -ne 0) {
      Start-Sleep 5
      [M]::ReadScreen($Process.MainWindowHandle)
      Start-Sleep 2
      $ui::FromHandle($Process.MainWindowHandle)
    }
  }
}
function Named([string] $Name) {
  $script:window.FindAll('Descendants', [System.Windows.Automation.Condition]::TrueCondition) |
    Where-Object { $_.Current.Name -eq $Name } | Select-Object -Last 1
}
function Click([string] $Name) {
  $e = Wait-For "button $Name" 40 { Named $Name }
  $r = $e.Current.BoundingRectangle
  [M]::SetCursorPos([int]($r.X + $r.Width / 2), [int]($r.Y + $r.Height / 2)) | Out-Null
  Start-Sleep -Milliseconds 300
  [M]::mouse_event(2, 0, 0, 0, [UIntPtr]::Zero); Start-Sleep -Milliseconds 80
  [M]::mouse_event(4, 0, 0, 0, [UIntPtr]::Zero)
}

$documents = [Environment]::GetFolderPath('MyDocuments')
$p = Start-Process $App -PassThru
$window = Window $p
Start-Sleep 12
Shot '1-first-start'
Write-Host "title: $($p.MainWindowTitle)"
Check 'title' ($p.MainWindowTitle -eq 'Mangatan Sync Preview 242')
Check 'own library' (Test-Path "$profileDir\library-0\documents\Mangatan\databases\mangayomiDb.isar")
Check 'nothing in Documents' (-not (Test-Path "$documents\Mangatan") -and -not (Test-Path "$documents\Mangayomi") -and -not (Test-Path "$documents\flutter_inappwebview"))
Check 'nothing in Roaming' (-not (Test-Path "$env:APPDATA\kodjodevf"))
Check 'nothing in Local' (-not (Test-Path "$env:LOCALAPPDATA\kodjodevf"))
Check 'links left alone' (-not (Test-Path 'HKCU:\Software\Classes\mangayomi'))
$p.CloseMainWindow() | Out-Null
$p.WaitForExit(20000) | Out-Null
Check 'closed' $p.HasExited

# That library, used as the live one of another app.
$live = "$env:USERPROFILE\live"
New-Item -ItemType Directory -Force "$live\Documents", "$live\AppData\Roaming\kodjodevf\Mangatan\dictionaries\jmdict" | Out-Null
Copy-Item "$profileDir\library-0\documents\Mangatan" "$live\Documents\Mangayomi" -Recurse
'x' | Set-Content "$live\AppData\Roaming\kodjodevf\Mangatan\dictionaries\jmdict\index"
$before = Get-ChildItem $live -Recurse -File | % { "$($_.FullName) $($_.Length) $($_.LastWriteTimeUtc.Ticks)" }

$p = Start-Process $App -PassThru
$window = Window $p
function At([int] $X, [int] $Y) {
  [M]::SetCursorPos([int]($X * 1.28), [int]($Y * 1.28)) | Out-Null
  Start-Sleep -Milliseconds 300
  [M]::mouse_event(2, 0, 0, 0, [UIntPtr]::Zero); Start-Sleep -Milliseconds 80
  [M]::mouse_event(4, 0, 0, 0, [UIntPtr]::Zero)
  Start-Sleep 1
}
function Keys([string] $K) { [System.Windows.Forms.SendKeys]::SendWait($K); Start-Sleep -Milliseconds 500 }
Start-Sleep 5
At 415 421
Start-Sleep 3
Shot '2-dialog'
Keys '{TAB}'; Keys '{TAB}'; Keys '{TAB}'
Shot '2b-focus'
Keys '{ENTER}'
Wait-For 'copied' 30 { Test-Path "$profileDir\next.txt" } | Out-Null
Start-Sleep 2
Shot '3-copied'
$after = Get-ChildItem $live -Recurse -File | % { "$($_.FullName) $($_.Length) $($_.LastWriteTimeUtc.Ticks)" }
Check 'live library unchanged' (($before -join "`n") -eq ($after -join "`n"))
Keys '{TAB}'; Keys '{TAB}'
Shot '3b-focus'
Keys '{ENTER}'
Wait-For 'old one closed' 30 { $p.HasExited } | Out-Null
$p = Wait-For 'new one' 30 { Get-Process mangayomi -ErrorAction Ignore | Select-Object -First 1 }
$window = Window $p
Start-Sleep 10
Shot '4-restarted'
Check 'uses the copy' ((Get-Content "$profileDir\current.txt") -eq 'library-1')
Check 'dictionary came along' (Test-Path "$profileDir\library-1\support\dictionaries\jmdict\index")
Check 'cleaned' (-not (Test-Path "$profileDir\library-1\copied.json"))
Check 'still nothing in Documents' (-not (Test-Path "$documents\Mangatan"))
$p.CloseMainWindow() | Out-Null

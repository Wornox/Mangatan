# Tries the app's real window on Windows, with builds from the public page.
param([Parameter(Mandatory)] [string] $App, [string] $Shots = "$env:RUNNER_TEMP\shots")
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Drawing, System.Windows.Forms
Add-Type -Namespace Win32 -Name Message -MemberDefinition @'
[DllImport("user32.dll")] public static extern bool PostMessage(IntPtr window, uint message, IntPtr w, IntPtr l);
'@
New-Item -ItemType Directory -Force $Shots | Out-Null
$ui = [System.Windows.Automation.AutomationElement]
$kept = "$env:LOCALAPPDATA\MangatanPreview"

function Wait-For([string] $What, [int] $Seconds, [scriptblock] $Test) {
  $end = (Get-Date).AddSeconds($Seconds)
  while ((Get-Date) -lt $end) {
    $found = & $Test
    if ($found) { return $found }
    Start-Sleep -Milliseconds 400
  }
  Save-Shot 'failed'
  throw "Timed out: $What"
}
function Save-Shot([string] $Name) {
  $size = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
  $image = [System.Drawing.Bitmap]::new($size.Width, $size.Height)
  $draw = [System.Drawing.Graphics]::FromImage($image)
  $draw.CopyFromScreen(0, 0, 0, 0, $image.Size)
  $image.Save("$Shots\$Name.png")
  $draw.Dispose(); $image.Dispose()
}
function Find([string] $Id) {
  $script:window.FindFirst('Descendants',
    [System.Windows.Automation.PropertyCondition]::new($ui::AutomationIdProperty, $Id))
}
function Text([string] $Id) { (Find $Id).Current.Name }
function Press([string] $Id) {
  (Find $Id).GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
}
function Items {
  (Find 'List').FindAll('Children', [System.Windows.Automation.PropertyCondition]::new(
      $ui::ControlTypeProperty, [System.Windows.Automation.ControlType]::ListItem))
}
function Select-Item($Item) {
  $Item.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select()
  Start-Sleep -Milliseconds 500
}
function Open-App([string] $List) {
  $script:process = if ($List) { Start-Process $App -ArgumentList "`"$List`"" -PassThru } else { Start-Process $App -PassThru }
  $script:window = Wait-For 'the window' 30 {
    $ui::RootElement.FindFirst('Children', [System.Windows.Automation.PropertyCondition]::new(
        $ui::ProcessIdProperty, $script:process.Id))
  }
}
function Close-App { $script:process.CloseMainWindow() | Out-Null; $script:process.WaitForExit(10000) | Out-Null }
# Presses "Delete all" and then a button of the question: 6 is Yes, 7 is No.
function Remove-All([string] $Answer) {
  Press 'RemoveAllButton'
  $button = Wait-For 'the question' 15 { Find $Answer }
  Save-Shot "delete-$Answer"
  # A plain Windows button, which has no Invoke pattern here: BM_CLICK.
  [Win32.Message]::PostMessage([IntPtr] $button.Current.NativeWindowHandle, 0xF5, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null
  Start-Sleep 1
}
function Check([string] $What, [bool] $Ok) {
  if (-not $Ok) { Save-Shot 'failed'; throw "Wrong: $What" }
  Write-Host "ok: $What"
}

Remove-Item $kept -Recurse -Force -ErrorAction Ignore
$list = "$env:RUNNER_TEMP\list.json"
# The two newest builds of the public page, and one whose checksum is wrong.
$url = 'https://github.com/Wornox/Mangatan/releases/download/preview/builds.json'
$builds = @((Invoke-RestMethod $url).builds | Where-Object windows |
    Sort-Object { $_.build }, { $_.date } -Descending | Select-Object -First 2) # The app's order.
$bad = $builds[1] | ConvertTo-Json -Depth 5 | ConvertFrom-Json
$bad.run = 1; $bad.build = 1; $bad.date = '2020-01-01T00:00:00Z'; $bad.windows.sha256 = '0' * 64
$good = @{ builds = $builds + $bad }
$good | ConvertTo-Json -Depth 5 | Set-Content $list -Encoding utf8

Open-App $list
Wait-For 'the list' 20 { (Items).Count -ge 3 } | Out-Null
Wait-For 'the heading' 10 { Text 'Heading' } | Out-Null
Save-Shot '1-list'
Check 'the newest build is picked' ((Text 'Heading') -eq $good.builds[0].title)

# A damaged download must not start.
Select-Item (Items)[2]
Press 'StartButton'
Wait-For 'the damage message' 180 { (Text 'Status') -like '*damaged*' } | Out-Null
Check 'a damaged download is refused' (-not (Get-Process mangayomi -ErrorAction Ignore))

Select-Item (Items)[1]
Press 'StartButton'
Wait-For 'the download to show' 30 { (Text 'Status') -like 'Downloading*%*' } | Out-Null
Save-Shot '2-download'
Wait-For 'the start' 240 { (Text 'Status') -like '*is starting*' } | Out-Null
$game = Wait-For 'the app window' 60 { Get-Process mangayomi -ErrorAction Ignore | Where-Object MainWindowTitle }
Check "an older build runs ($($game.MainWindowTitle))" $true
Start-Sleep 5
Save-Shot '3-started'

Press 'StartButton'
Wait-For 'the open message' 20 { (Text 'Status') -like '*Close it*' } | Out-Null
Check 'a second start is refused while the app is open' (@(Get-Process mangayomi).Count -eq 1)

# Deleting all builds leaves the open one, and never touches the library.
New-Item -ItemType Directory -Force "$kept\app-111", "$kept\profile\library-1", "$kept\app-notes" | Out-Null
Set-Content "$kept\app-111\mangayomi.exe" 'x'
Set-Content "$kept\profile\library-1\keep.txt" 'x'
$open = (Get-ChildItem $kept -Directory | Where-Object Name -Match '^app-\d+$' | Where-Object Name -NE 'app-111').FullName
$files = (Get-ChildItem $open -Recurse -File).Count
Remove-All 7
Check 'answering No deletes nothing' (Test-Path "$kept\app-111")
Remove-All 6
Wait-For 'the note about the open build' 30 { (Text 'ListNote') -like '*could not be deleted*' } | Out-Null
Check 'the other build is deleted' (-not (Test-Path "$kept\app-111"))
Check 'the open build is complete' ((Get-ChildItem $open -Recurse -File).Count -eq $files)
$game | Stop-Process -Force # Started by this script.
Close-App

# While a build is published the list is missing for a moment: first both files
# are, then only the copy is there.
$web = "$env:RUNNER_TEMP\web"
New-Item -ItemType Directory -Force $web | Out-Null
$server = Start-Process python -ArgumentList '-m', 'http.server', '8123', '--bind', '127.0.0.1', '-d', "`"$web`"" -PassThru -WindowStyle Hidden
Open-App 'http://127.0.0.1:8123/builds.json'
Start-Sleep 8
Check 'it says that it is still looking' ((Text 'ListNote') -like 'Still looking*')
Copy-Item $list "$web\builds-copy.json"
Wait-For 'the list after the gap' 20 { (Items).Count -ge 3 } | Out-Null
Check 'a list that is missing for a moment still loads' $true
Close-App
$server | Stop-Process -Force

# Without a connection, the downloaded build is still there.
Open-App 'https://127.0.0.1:9/builds.json'
Wait-For 'the offline list' 90 { (Items).Count -eq 1 } | Out-Null
Check 'offline shows the build on this PC' ((Text 'StartButton') -eq 'Start')
Check 'it names the reason' ((Text 'ListNote') -like '*Reason: *')
Save-Shot '4-offline'
Press 'RemoveButton'
Wait-For 'the removal' 20 { (Text 'Status') -like 'Removed*' } | Out-Null
Check 'its folder is gone' (-not (Test-Path $open))
Close-App

New-Item -ItemType Directory -Force "$kept\app-222", "$kept\app-333" | Out-Null
Set-Content "$kept\app-222\mangayomi.exe" 'x'
Open-App $list
Wait-For 'the list' 20 { (Items).Count -ge 3 } | Out-Null
Remove-All 6
Wait-For 'the end of deleting' 30 { (Text 'ListNote') -like 'Deleted 2*' } | Out-Null
Check 'all downloaded builds are gone' (-not (Get-ChildItem $kept -Directory | Where-Object Name -Match '^app-\d+$'))
Check 'the library and other folders stay' ((Test-Path "$kept\profile\library-1\keep.txt") -and (Test-Path "$kept\app-notes"))
Check 'the button is off when there is nothing to delete' (-not (Find 'RemoveAllButton').Current.IsEnabled)
Save-Shot '5-deleted'
Close-App

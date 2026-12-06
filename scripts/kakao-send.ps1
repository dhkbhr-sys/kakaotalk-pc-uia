param([Parameter(Mandatory)][string]$Title, [string]$TextFile = '', [switch]$Send, [switch]$SendExisting, [switch]$Clear, [string]$Shot = '', [int]$RequireIdleSec = 0)
# Send a KakaoTalk message through UI Automation only (no mouse, keyboard or clipboard):
# input box ValuePattern.SetValue -> read back -> (with -Send) Invoke the "전송" button.
# Text already in the input box: stops, or with -SendExisting sends that text as it is first.
# -Shot <png>: save a screenshot of the chat window's rectangle (only meaningful if it is not covered).
# -RequireIdleSec N: do nothing ("user active, skip") unless keyboard/mouse were idle for N seconds — setting the input box
#   can pull keyboard focus into KakaoTalk, so keys the user is pressing elsewhere land in the chat.
# Measured with Notepad in front: KakaoTalk itself jumps to the front and takes the keyboard whenever its input
#   text changes or the send button is pressed (also with COM UIA AutoSetFocus off; window messages are ignored while it is
#   in the back). So after each step the window that was in front before is put back right away (FrontBack).
if ($RequireIdleSec -gt 0) {
    Add-Type 'using System;using System.Runtime.InteropServices;public class Idle{[StructLayout(LayoutKind.Sequential)]struct LII{public uint cbSize;public uint dwTime;}[DllImport("user32.dll")]static extern bool GetLastInputInfo(ref LII p);public static uint Seconds(){var l=new LII();l.cbSize=(uint)Marshal.SizeOf(l);GetLastInputInfo(ref l);return ((uint)Environment.TickCount-l.dwTime)/1000;}}'
    $idle = [Idle]::Seconds()
    if ($idle -lt $RequireIdleSec) { "user active, skip (idle ${idle}s < ${RequireIdleSec}s)"; exit 2 }
}
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, System.Drawing
Add-Type 'using System;using System.Text;using System.Runtime.InteropServices;public class TW{public delegate bool CB(IntPtr h,IntPtr l);[DllImport("user32.dll")]public static extern bool SetProcessDPIAware();[DllImport("user32.dll")]public static extern bool EnumWindows(CB cb,IntPtr l);[DllImport("user32.dll")]public static extern bool IsWindowVisible(IntPtr h);[DllImport("user32.dll",CharSet=CharSet.Unicode)]public static extern int GetWindowText(IntPtr h,StringBuilder s,int n);public static IntPtr Find(string t){IntPtr r=IntPtr.Zero;int n=0;EnumWindows((h,l)=>{var sb=new StringBuilder(256);GetWindowText(h,sb,256);if(IsWindowVisible(h)&&sb.ToString()==t){r=h;n++;}return true;},IntPtr.Zero);return n==1?r:IntPtr.Zero;}}'
[TW]::SetProcessDPIAware() | Out-Null
Add-Type 'using System;using System.Runtime.InteropServices;public class FB{[DllImport("user32.dll")]public static extern IntPtr GetForegroundWindow();[DllImport("user32.dll")]static extern uint GetWindowThreadProcessId(IntPtr h,IntPtr p);[DllImport("kernel32.dll")]static extern uint GetCurrentThreadId();[DllImport("user32.dll")]static extern bool AttachThreadInput(uint a,uint b,bool f);[DllImport("user32.dll")]static extern bool SetForegroundWindow(IntPtr h);[DllImport("user32.dll")]static extern bool BringWindowToTop(IntPtr h);public static bool Back(IntPtr prev){var fg=GetForegroundWindow();if(prev==IntPtr.Zero||fg==prev)return true;uint t1=GetWindowThreadProcessId(fg,IntPtr.Zero),t0=GetCurrentThreadId();AttachThreadInput(t0,t1,true);BringWindowToTop(prev);SetForegroundWindow(prev);AttachThreadInput(t0,t1,false);return GetForegroundWindow()==prev;}}'
$prevFront = [FB]::GetForegroundWindow()
$A = [System.Windows.Automation.AutomationElement]
$h = [TW]::Find($Title)
if ($h -eq [IntPtr]::Zero) { "window '$Title' not found (or more than one)"; exit 1 }
function FrontBack { if ($prevFront -ne $h) { $script:frontOk = [FB]::Back($prevFront) } }
$root = $A::FromHandle($h)
$all = $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
$inp = $null; $btn = $null; $hdr = $null
foreach ($el in $all) {
    $c = $el.Current
    if ($c.ClassName -like 'TextObjectTextArea*' -and $c.ControlType.ProgrammaticName -eq 'ControlType.Edit') { $inp = $el }
    if ($c.ControlType.ProgrammaticName -eq 'ControlType.Button' -and $c.Name -eq '전송') { $btn = $el }
    if (-not $hdr -and $c.ControlType.ProgrammaticName -eq 'ControlType.Text' -and $c.ClassName -like 'BaseText*') { $hdr = $c.Name }
}
if (-not $inp -or -not $btn) { "input or send button not found"; exit 1 }
"room header: $hdr"
if ($hdr -ne $Title) { "header does not match window title, stop"; exit 1 }
$vp = $inp.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
function Shoot {
    if (-not $Shot) { return }
    $r = $root.Current.BoundingRectangle
    $bmp = New-Object System.Drawing.Bitmap ([int]$r.Width), ([int]$r.Height)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.CopyFromScreen([int]$r.X, [int]$r.Y, 0, 0, $bmp.Size)
    $bmp.Save($Shot); $g.Dispose(); $bmp.Dispose()
    "shot: $Shot"
}
if ($Clear) { $vp.SetValue(''); FrontBack; "cleared: [" + $vp.Current.Value + "]"; exit 0 }
if (-not $TextFile) { "input now: [" + $vp.Current.Value + "]"; exit 0 }
$invoke = $btn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern)
function ChatItems { $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition) |
    Where-Object { $_.Current.ClassName -eq 'CommonChatItemDelegate' } | ForEach-Object { $_.Current.Name } }
$before = $vp.Current.Value
if ($before.Trim()) {
    if (-not ($Send -and $SendExisting)) { "input not empty, stop: [$before]"; exit 1 }
    "sending existing input first: [$before]"
    $invoke.Invoke(); FrontBack
    Start-Sleep -Milliseconds 1500
    $left = $vp.Current.Value
    "input after existing send: [$left]"
    if ($left.Trim()) { "existing text not sent, stop"; exit 1 }
}
$text = (Get-Content -LiteralPath $TextFile -Raw -Encoding UTF8).Trim() -replace "`r`n", "`n"
$vp.SetValue($text)
if (-not $Shot) { FrontBack }   # with -Shot the chat window must stay in front until the screenshot
Start-Sleep -Milliseconds 400
$now = $vp.Current.Value
"input after set:"; $now
$same = (($now -replace "`r", '') -eq $text)
"matches: $same"
Shoot; FrontBack
if ($Send) {
    if (-not $same) { "mismatch, not sending"; exit 1 }
    $invoke.Invoke(); FrontBack
    Start-Sleep -Milliseconds 1500
    "input after send: [" + $vp.Current.Value + "]"
    $first = ($text -split "`n")[0]
    $items = @(ChatItems)
    "last chat item: " + ($items | Select-Object -Last 1)
    "sent item found: " + [bool]($items | Where-Object { $_.Contains($first) })
}
if ($prevFront -ne $h) { "front window put back: " + [bool]$script:frontOk }

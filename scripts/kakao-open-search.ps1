param([Parameter(Mandatory)][string]$Room)
# 카톡 메인 창 검색(채팅방, 참여자 검색)에 방 이름을 넣고, 이름이 정확히 같은 방을 골라 Enter 메시지로 연다. 마우스·키보드 안 씀.
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
Add-Type 'using System;using System.Text;using System.Runtime.InteropServices;public class KO{public delegate bool CB(IntPtr h,IntPtr l);[DllImport("user32.dll")]public static extern bool EnumWindows(CB cb,IntPtr l);[DllImport("user32.dll")]public static extern bool IsWindowVisible(IntPtr h);[DllImport("user32.dll")]public static extern bool PostMessage(IntPtr h,uint m,IntPtr w,IntPtr l);[DllImport("user32.dll",CharSet=CharSet.Unicode)]public static extern int GetWindowText(IntPtr h,StringBuilder s,int n);public static IntPtr Find(string t){IntPtr r=IntPtr.Zero;EnumWindows((h,l)=>{var sb=new StringBuilder(256);GetWindowText(h,sb,256);if(IsWindowVisible(h)&&sb.ToString()==t)r=h;return true;},IntPtr.Zero);return r;}}'
if ([KO]::Find($Room) -ne [IntPtr]::Zero) { "already open: $Room"; exit 0 }
$TS = [System.Windows.Automation.TreeScope]::Descendants; $T = [System.Windows.Automation.Condition]::TrueCondition
$h = [KO]::Find('카카오톡')
if ($h -eq [IntPtr]::Zero) {
    # 메인 창이 트레이에 숨어 있으면 kakao-main.ps1로 되살린다.
    $mm = ((& (Join-Path $PSScriptRoot 'kakao-main.ps1') | Out-String).Trim() -replace '\s+', ' ')
    $h = [KO]::Find('카카오톡')
    if ($h -eq [IntPtr]::Zero) { "main window not visible ($mm)"; exit 1 }
    Start-Sleep -Milliseconds 800
}
$root = [System.Windows.Automation.AutomationElement]::FromHandle($h)
$box = $root.FindAll($TS, $T) | Where-Object { $_.Current.Name -eq '채팅방, 참여자 검색' } | Select-Object -First 1
if (-not $box) {
  $btn = $root.FindAll($TS, $T) | Where-Object { $_.Current.Name -like '통합검색*' } | Select-Object -First 1
  $btn.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep -Milliseconds 1000
  $box = $root.FindAll($TS, $T) | Where-Object { $_.Current.Name -eq '채팅방, 참여자 검색' } | Select-Object -First 1
}
$vp = $box.GetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern)
$vp.SetValue($Room); Start-Sleep -Milliseconds 1000
$item = $root.FindAll($TS, $T) | Where-Object { $_.Current.ClassName -like 'ChatRoomItemDelegate*' -and (($_.Current.Name -split ',') | ForEach-Object { $_.Trim() }) -contains $Room } | Select-Object -First 1
if (-not $item) { $vp.SetValue(''); "room '$Room' not found in search"; exit 1 }
$item.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
$item.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select()
Start-Sleep -Milliseconds 300
[KO]::PostMessage($h, 0x100, [IntPtr]0x0D, [IntPtr]0x001C0001) | Out-Null
[KO]::PostMessage($h, 0x101, [IntPtr]0x0D, [IntPtr]0xC01C0001) | Out-Null
$ok = $false; foreach ($i in 1..10) { Start-Sleep -Milliseconds 500; if ([KO]::Find($Room) -ne [IntPtr]::Zero) { $ok = $true; break } }
try { $vp.SetValue('') } catch {}
if ($ok) { "opened: $Room" } else { "invoked but no '$Room' window appeared"; exit 1 }

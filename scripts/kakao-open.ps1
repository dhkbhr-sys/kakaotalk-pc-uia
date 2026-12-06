param([Parameter(Mandatory)][string]$Room)
# 카톡 메인 창("카카오톡")의 채팅 목록에서 이름이 "<Room>,"으로 시작하는 방을 UI Automation Invoke로 연다(마우스·키보드 안 씀).
# 목록에 지금 보이는 방만 열 수 있다(메시지가 자주 오는 방은 보통 위쪽에 있음). 목록에 없으면 kakao-open-search.ps1을 쓴다.
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
Add-Type 'using System;using System.Text;using System.Runtime.InteropServices;public class TW3{public delegate bool CB(IntPtr h,IntPtr l);[DllImport("user32.dll")]public static extern bool EnumWindows(CB cb,IntPtr l);[DllImport("user32.dll")]public static extern bool IsWindowVisible(IntPtr h);[DllImport("user32.dll")]public static extern bool PostMessage(IntPtr h,uint m,IntPtr w,IntPtr l);[DllImport("user32.dll")]public static extern bool IsIconic(IntPtr h);[DllImport("user32.dll")]public static extern bool ShowWindow(IntPtr h,int c);[DllImport("user32.dll",CharSet=CharSet.Unicode)]public static extern int GetWindowText(IntPtr h,StringBuilder s,int n);public static int Count(string t){int n=0;EnumWindows((h,l)=>{var sb=new StringBuilder(256);GetWindowText(h,sb,256);if(IsWindowVisible(h)&&sb.ToString()==t)n++;return true;},IntPtr.Zero);return n;}public static IntPtr Find(string t){IntPtr r=IntPtr.Zero;EnumWindows((h,l)=>{var sb=new StringBuilder(256);GetWindowText(h,sb,256);if(IsWindowVisible(h)&&sb.ToString()==t)r=h;return true;},IntPtr.Zero);return r;}}'
if ([TW3]::Count($Room) -ge 1) { "already open: $Room"; exit 0 }
$h = [TW3]::Find('카카오톡')
if ($h -eq [IntPtr]::Zero) {
    # 메인 창이 트레이에 숨어 있으면 kakao-main.ps1로 되살린다.
    $mm = ((& (Join-Path $PSScriptRoot 'kakao-main.ps1') | Out-String).Trim() -replace '\s+', ' ')
    $h = [TW3]::Find('카카오톡')
    if ($h -eq [IntPtr]::Zero) { "main window not visible ($mm)"; exit 1 }
    Start-Sleep -Milliseconds 800
}
# 최소화돼 있으면 방 목록이 1개만 읽힌다. 활성화하지 않고 복원(SW_SHOWNOACTIVATE)한다.
if ([TW3]::IsIconic($h)) { [TW3]::ShowWindow($h, 4) | Out-Null; Start-Sleep -Milliseconds 800 }
$root = [System.Windows.Automation.AutomationElement]::FromHandle($h)
$all = $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
$tab = $null; $item = $null
foreach ($el in $all) {
    $c = $el.Current
    if (-not $tab -and $c.ClassName -like 'TabMenuButton*' -and $c.Name -eq '채팅') { $tab = $el }
    if (-not $item -and $c.ClassName -like 'ChatRoomItemDelegate*' -and $c.Name.StartsWith("$Room,")) { $item = $el }
}
if (-not $item -and $tab) {
    # 친구 탭이 보이고 있으면 채팅 탭으로 바꾼 뒤 다시 찾는다
    $tab.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    Start-Sleep -Milliseconds 800
    $all = $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
    foreach ($el in $all) { $c = $el.Current; if ($c.ClassName -like 'ChatRoomItemDelegate*' -and $c.Name.StartsWith("$Room,")) { $item = $el; break } }
}
if (-not $item) { "room '$Room' not in the visible chat list"; exit 1 }
# Invoke만으로는 방이 안 열린다. 그 항목을 고른 뒤 메인 창에 Enter를 메시지로 넣는다(포커스·키보드 안 건드림).
$item.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
$item.GetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern).Select()
Start-Sleep -Milliseconds 300
[TW3]::PostMessage($h, 0x100, [IntPtr]0x0D, [IntPtr]0x001C0001) | Out-Null
[TW3]::PostMessage($h, 0x101, [IntPtr]0x0D, [IntPtr]0xC01C0001) | Out-Null
foreach ($i in 1..10) {
    Start-Sleep -Milliseconds 500
    if ([TW3]::Count($Room) -ge 1) { "opened: $Room"; exit 0 }
}
"invoked but no '$Room' window appeared"; exit 1

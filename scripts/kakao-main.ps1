param([switch]$DryRun)
# 카톡 메인 창('카카오톡')이 트레이(알림 영역)에 숨어 있으면 되살린다.
# 방 찾기(kakao-open, kakao-open-search)는 보이는 메인 창에서만 되기 때문에 그 앞에서 부른다.
#  - 방법 1: 이미 떠 있는 카톡 실행 파일을 한 번 더 실행한다. 카톡이 스스로 메인 창을 보인다.
#  - 방법 2: 그래도 안 보이면 숨은 창에 ShowWindow(SW_SHOWNOACTIVATE).
#  - 보이고 나면 원래 앞에 있던 창을 다시 앞으로 돌린다(쓰던 창의 키보드를 뺏지 않게).
#  - -DryRun: 지금 상태와 할 일만 보여 주고 아무것도 바꾸지 않는다.
# 출력 첫 단어: visible(이미 보임) / shown(되살림) / dryrun / FAIL. 종료 코드 0 = 보임·되살림·dryrun, 1 = 실패.
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
if (-not ('KMain' -as [type])) {
Add-Type @'
using System; using System.Text; using System.Runtime.InteropServices;
public class KMain {
  public delegate bool CB(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] public static extern bool EnumWindows(CB cb, IntPtr l);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint p);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
  [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("kernel32.dll")] static extern uint GetCurrentThreadId();
  [DllImport("user32.dll", EntryPoint="GetWindowThreadProcessId")] static extern uint ThreadOf(IntPtr h, IntPtr p);
  [DllImport("user32.dll")] static extern bool AttachThreadInput(uint a, uint b, bool f);
  [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr h);
  [DllImport("user32.dll")] static extern bool BringWindowToTop(IntPtr h);
  // 카톡 프로세스의 최상위 창 중 제목이 title이고 클래스가 Qt…QWindowIcon인 것. visible=true면 보이는 창, false면 숨은 창.
  public static IntPtr FindMain(uint[] pids, bool visible, string title) {
    IntPtr r = IntPtr.Zero;
    EnumWindows((h, l) => {
      uint p; GetWindowThreadProcessId(h, out p);
      if (Array.IndexOf(pids, p) < 0 || IsWindowVisible(h) != visible) return true;
      var t = new StringBuilder(256); GetWindowText(h, t, 256);
      var c = new StringBuilder(256); GetClassName(h, c, 256);
      string cs = c.ToString();
      if (t.ToString() == title && cs.StartsWith("Qt") && cs.EndsWith("QWindowIcon")) { r = h; return false; }
      return true; }, IntPtr.Zero);
    return r;
  }
  public static string Title(IntPtr h) { var t = new StringBuilder(256); GetWindowText(h, t, 256); return t.ToString(); }
  // 원래 앞에 있던 창을 다시 앞으로
  public static bool Back(IntPtr prev) {
    var fg = GetForegroundWindow(); if (prev == IntPtr.Zero || fg == prev) return true;
    uint t1 = ThreadOf(fg, IntPtr.Zero), t0 = GetCurrentThreadId();
    AttachThreadInput(t0, t1, true); BringWindowToTop(prev); SetForegroundWindow(prev); AttachThreadInput(t0, t1, false);
    return GetForegroundWindow() == prev;
  }
}
'@
}
[KMain]::SetProcessDPIAware() | Out-Null
$title = '카카오톡'
$proc = @(Get-Process KakaoTalkUI -ErrorAction SilentlyContinue)
if (-not $proc.Count) { 'FAIL: 카톡이 안 켜져 있음'; exit 1 }
$pids = [uint32[]]@($proc | ForEach-Object { $_.Id })
$vis = [KMain]::FindMain($pids, $true, $title)
if ($vis -ne [IntPtr]::Zero) { 'visible: 메인 창이 이미 보임'; exit 0 }
$hid = [KMain]::FindMain($pids, $false, $title)
$exe = $proc[0].Path
$fg = [KMain]::GetForegroundWindow()

if ($DryRun) {
    "dryrun: 메인 창 숨음(숨은 창 $(if ($hid -ne [IntPtr]::Zero) { '있음' } else { '없음' }))"
    if ($hid -eq [IntPtr]::Zero) { '  할 일: 숨은 메인 창이 없어 실패로 끝남' }
    else { "  할 일: 1) '$exe' 다시 실행 후 최대 5초 기다림 2) 안 보이면 숨은 창에 ShowWindow 3) 앞 창 '$([KMain]::Title($fg))' 되돌림" }
    exit 0
}
if ($hid -eq [IntPtr]::Zero) { 'FAIL: 숨은 메인 창도 못 찾음'; exit 1 }

$how = ''
# 방법 1: 카톡을 한 번 더 실행. 부르는 셸이 끝날 때 같이 꺼지지 않게 WMI로 띄운다.
try { Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{ CommandLine = "`"$exe`"" } | Out-Null } catch {}
foreach ($i in 1..10) { Start-Sleep -Milliseconds 500; $vis = [KMain]::FindMain($pids, $true, $title); if ($vis -ne [IntPtr]::Zero) { $how = '다시 실행'; break } }
# 방법 2: 숨은 창을 활성화하지 않고 보이게
if ($vis -eq [IntPtr]::Zero) {
    [KMain]::ShowWindow($hid, 4) | Out-Null
    foreach ($i in 1..6) { Start-Sleep -Milliseconds 500; $vis = [KMain]::FindMain($pids, $true, $title); if ($vis -ne [IntPtr]::Zero) { $how = 'ShowWindow'; break } }
}
if ($vis -eq [IntPtr]::Zero) { [void][KMain]::Back($fg); 'FAIL: 메인 창을 되살리지 못함(다시 실행·ShowWindow 모두)'; exit 1 }
Start-Sleep -Milliseconds 500
$back = [KMain]::Back($fg)
"shown: 메인 창 되살림(방법 $how, 앞 창 되돌림 $back)"
exit 0

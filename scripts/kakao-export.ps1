param([Parameter(Mandatory)][string]$Room, [Parameter(Mandatory)][string]$Path, [int]$TimeoutSec = 300, [switch]$KeepOpen)
# 카톡 방 대화를 txt로 내보낸다. 키보드는 안 쓰고, 마우스는 메뉴 위에 한 번 올리기만 한다(끝나면 커서를 제자리로).
#  1) 방 창이 없으면 kakao-open-search.ps1로 연다(검색 칸 + Enter 메시지).
#  2) 방 창의 '더보기'(≡)를 UI Automation으로 누른다 → '컨텍스트 메뉴' 창.
#  3) '대화 내용' 항목 위에 커서만 올려 하위 메뉴를 연다(UIA Invoke로는 메뉴가 그냥 닫힌다).
#  4) 하위 메뉴 '대화 내보내기'를 UIA Invoke → 저장 창은 save-dialog.ps1 -Path.
#     하위 메뉴에는 '대화 내용 모두 삭제'도 있다. 이름이 '대화 내보내기'로 시작하는 항목만 누른다.
#  5) '대화 내보내기' 진행 창이 '완료 100%'가 될 때까지 기다린 뒤 닫는다.
#     진행 중(예: 22%)에 닫으면 내보내기가 멈춰 앞부분만 저장된다(큰 방은 40초쯤 걸림).
#  6) 커서를 원래 자리로 돌리고, 이 스크립트가 연 방 창은 닫는다(-KeepOpen이면 둠).
# 끝나면 'exported: <경로> (<줄 수> lines, last <마지막 날짜>)' / 실패면 'FAIL: …'(exit 1).
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.Encoding]::UTF8
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
Add-Type @'
using System; using System.Text; using System.Collections.Generic; using System.Runtime.InteropServices;
public class KX {
  public delegate bool CB(IntPtr h, IntPtr l);
  [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
  [DllImport("user32.dll")] public static extern bool EnumWindows(CB cb, IntPtr l);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint p);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int x, int y);
  [DllImport("user32.dll")] public static extern bool GetCursorPos(out POINT p);
  [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  public struct POINT { public int X, Y; }
  public static List<IntPtr> Wins(uint[] pids) {
    var list = new List<IntPtr>();
    EnumWindows((h, l) => { if (IsWindowVisible(h)) { uint p; GetWindowThreadProcessId(h, out p); if (Array.IndexOf(pids, p) >= 0) list.Add(h); } return true; }, IntPtr.Zero);
    return list;
  }
  public static string Text(IntPtr h) { var sb = new StringBuilder(256); GetWindowText(h, sb, 256); return sb.ToString(); }
}
'@
[KX]::SetProcessDPIAware() | Out-Null
$TS = [System.Windows.Automation.TreeScope]::Descendants; $T = [System.Windows.Automation.Condition]::TrueCondition
$CT = [System.Windows.Automation.ControlType]
function Pids { [uint32[]]@((Get-Process KakaoTalkUI -ErrorAction Stop).Id) }
function Win([string]$title) { [KX]::Wins((Pids)) | Where-Object { [KX]::Text($_) -eq $title } | Select-Object -First 1 }
function Els($h) { [System.Windows.Automation.AutomationElement]::FromHandle($h).FindAll($TS, $T) }
function Fail([string]$m) { "FAIL: $m"; exit 1 }

$menuTitle = '컨텍스트 메뉴'; $dlgTitle = '대화 내보내기'
$cursor = New-Object KX+POINT; [KX]::GetCursorPos([ref]$cursor) | Out-Null
$opened = $false; $saveStarted = $false; $exportOk = $false
try {
    # 1) 방 창
    if (-not (Win $Room)) {
        $r = & powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'kakao-open-search.ps1') -Room $Room 2>&1 | Out-String
        $opened = $true
        $w = $null; foreach ($i in 1..10) { $w = Win $Room; if ($w) { break }; Start-Sleep -Milliseconds 500 }
        if (-not $w) { Fail "방을 못 엶: $Room ($($r.Trim()))" }
        Start-Sleep -Milliseconds 800
    }
    $roomWin = Win $Room
    # 같은 이름 창(내보내기 진행 창 등)이 남아 있으면 먼저 닫는다
    foreach ($old in @([KX]::Wins((Pids)) | Where-Object { [KX]::Text($_) -eq $dlgTitle })) { [KX]::PostMessage($old, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null }

    # 2) 더보기
    $more = Els $roomWin | Where-Object { $_.Current.Name -eq '더보기' -and $_.Current.ControlType -eq $CT::Button } | Select-Object -First 1
    if (-not $more) { Fail "'더보기' 버튼 없음" }
    $more.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    $menu = $null; foreach ($i in 1..10) { Start-Sleep -Milliseconds 300; $menu = Win $menuTitle; if ($menu) { break } }
    if (-not $menu) { Fail '더보기 메뉴가 안 열림' }

    # 3) '대화 내용' 위에 커서 → 하위 메뉴
    $talk = Els $menu | Where-Object { $_.Current.ControlType -eq $CT::MenuItem -and $_.Current.Name.StartsWith('대화 내용') } | Select-Object -First 1
    if (-not $talk) { Fail "'대화 내용' 메뉴 없음" }
    $b = $talk.Current.BoundingRectangle
    [KX]::SetCursorPos([int]($b.X + 20), [int]($b.Y + $b.Height / 2)) | Out-Null; Start-Sleep -Milliseconds 300
    [KX]::SetCursorPos([int]($b.X + $b.Width / 2), [int]($b.Y + $b.Height / 2)) | Out-Null
    $export = $null
    foreach ($i in 1..10) {
        Start-Sleep -Milliseconds 300
        foreach ($m in @([KX]::Wins((Pids)) | Where-Object { [KX]::Text($_) -eq $menuTitle })) {
            $export = Els $m | Where-Object { $_.Current.ControlType -eq $CT::MenuItem -and $_.Current.Name.StartsWith('대화 내보내기') } | Select-Object -First 1
            if ($export) { break }
        }
        if ($export) { break }
    }
    if (-not $export) { Fail "'대화 내보내기' 메뉴가 안 보임" }

    # 4) 내보내기 → 저장 창
    if (Test-Path -LiteralPath $Path) { Remove-Item -LiteralPath $Path -Force }
    $saveStarted = $true   # 여기서부터 실패하면 반쯤 쓴 $Path를 finally에서 지운다
    $export.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
    [KX]::SetCursorPos($cursor.X, $cursor.Y) | Out-Null
    $s = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $PSScriptRoot 'save-dialog.ps1') -Path $Path 2>&1 | Out-String
    if ($s -notmatch 'saved:') { Fail ("저장 창 처리 실패: " + ($s.Trim() -replace '\s+', ' ')) }

    # 5) 완료 100%까지 기다렸다 닫기
    $done = $false; $end = (Get-Date).AddSeconds($TimeoutSec)
    while ((Get-Date) -lt $end) {
        $d = Win $dlgTitle
        if ($d) {
            $els = @(Els $d); $names = @($els | ForEach-Object { $_.Current.Name })
            if (($names -contains '완료') -and ($names -contains '100%')) {
                $x = $els | Where-Object { $_.Current.ControlType -eq $CT::Button -and $_.Current.ClassName -eq 'ControlButton' } | Select-Object -First 1
                if ($x) { $x.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() } else { [KX]::PostMessage($d, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null }
                $done = $true; break
            }
        }
        Start-Sleep -Milliseconds 700
    }
    if (-not $done) { Fail "내보내기가 ${TimeoutSec}초 안에 안 끝남(창을 닫지 않고 둠)" }

    # 결과 확인
    $lines = [IO.File]::ReadAllLines($Path, [Text.Encoding]::UTF8)
    $lastDate = ($lines | Where-Object { $_ -match '^-{10,} \d{4}년' } | Select-Object -Last 1) -replace '-', '' -replace '^\s+|\s+$', ''
    if ($lines.Count -lt 2 -or -not $lines[0].StartsWith($Room)) { Fail "내보낸 파일 첫 줄이 방 이름과 다름: $($lines[0])" }
    $exportOk = $true
    "exported: $Path ($($lines.Count) lines, last $lastDate)"
} finally {
    # 저장을 시작한 뒤 실패(시간 초과·첫 줄 다름 등)로 끝나면 반쯤 쓴 파일이 남지 않게 지운다.
    if ($saveStarted -and -not $exportOk -and (Test-Path -LiteralPath $Path)) { Remove-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue }
    [KX]::SetCursorPos($cursor.X, $cursor.Y) | Out-Null
    if ($opened -and -not $KeepOpen) {
        $w = Win $Room; if ($w) { [KX]::PostMessage($w, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null }
    }
}

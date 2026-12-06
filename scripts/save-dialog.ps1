param([string]$Path = '', [int]$TimeoutSec = 15, [string]$Title = '다른 이름으로 저장', [switch]$Cancel)
# 열려 있는 Windows 표준 "다른 이름으로 저장"(#32770) 창의 파일 이름 칸에 전체 경로를 넣고 저장 버튼을 누른다.
# -Title 열기 : "열기"(파일 선택) 창에도 똑같이 쓴다.
# -Cancel     : 그 창의 취소 버튼만 눌러 닫는다.
# 마우스·키보드·클립보드는 쓰지 않는다.
# 알아 둘 것
#  - 이름 칸은 컨트롤 id 1001(저장 창) / 1148(열기 창, 콤보 안)이다. 주소 표시줄·검색 칸 안의 Edit는 건너뛴다.
#    "창 안에서 처음 나오는 Edit"로 찾으면 주소 표시줄 Edit가 먼저 잡혀 경로가 엉뚱한 데 들어갈 수 있다.
#  - WM_SETTEXT로 넣은 글은 카톡(Qt)·크롬 저장 창이 무시하고 기본 이름으로 저장한다.
#    전부 고른 뒤 EM_REPLACESEL(붙여넣기와 같은 입력)로 넣고, 다시 읽어 확인한 뒤 저장하고, 파일이 생겼는지까지 본다.
#  - 실패하면 exit 1. 부르는 쪽은 화면 좌표 클릭·키 입력으로 대신하지 말 것 — 다른 창에 글이 들어갈 수 있다.
#    출력 'default name:'의 기본 이름으로 저장됐는지 찾아보고, 창이 남았으면 -Cancel로 닫고 처음부터 다시 한다.
Add-Type -TypeDefinition @'
using System; using System.Text; using System.Runtime.InteropServices;
public class SD2 {
  public delegate bool CB(IntPtr h, IntPtr l);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindow(string c, string t);
  [DllImport("user32.dll")] public static extern bool EnumChildWindows(IntPtr p, CB cb, IntPtr l);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetClassName(IntPtr h, StringBuilder s, int n);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr SendMessage(IntPtr h, uint m, IntPtr w, string l);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr SendMessage(IntPtr h, uint m, IntPtr w, StringBuilder l);
  [DllImport("user32.dll")] public static extern IntPtr SendMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] public static extern IntPtr GetDlgItem(IntPtr h, int id);
  [DllImport("user32.dll")] public static extern IntPtr GetParent(IntPtr h);
  [DllImport("user32.dll")] public static extern int GetDlgCtrlID(IntPtr h);
  [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr h);
  static string Cls(IntPtr h) { var sb = new StringBuilder(64); GetClassName(h, sb, 64); return sb.ToString(); }
  // 주소 표시줄·검색 칸 안의 Edit인지
  static bool InBar(IntPtr h, IntPtr dlg) {
    for (IntPtr p = GetParent(h); p != IntPtr.Zero && p != dlg; p = GetParent(p)) {
      string c = Cls(p); if (c == "Address Band Root" || c == "ReBarWindow32" || c == "SearchEditBoxWrapperClass" || c == "UniversalSearchBand") return true;
    }
    return false;
  }
  // 파일 이름 칸: 주소 표시줄·검색 칸 밖의 컨트롤 id 1001 Edit(저장 창).
  // 없으면 주소 표시줄·검색 칸 밖의 보이는 Edit(부모가 ComboBox — 열기 창은 id 1148)
  public static IntPtr FileEdit(IntPtr dlg) {
    IntPtr byId = IntPtr.Zero, other = IntPtr.Zero;
    EnumChildWindows(dlg, (h, l) => {
      if (Cls(h) == "Edit") {
        if (GetDlgCtrlID(h) == 1001 && byId == IntPtr.Zero && !InBar(h, dlg)) byId = h;
        else if (other == IntPtr.Zero && IsWindowVisible(h) && Cls(GetParent(h)) == "ComboBox" && !InBar(h, dlg)) other = h;
      }
      return true; }, IntPtr.Zero);
    return byId != IntPtr.Zero ? byId : other;
  }
  public static string Text(IntPtr h) { var sb = new StringBuilder(1024); SendMessage(h, 0x000D, (IntPtr)1024, sb); return sb.ToString(); }
}
'@
$end = (Get-Date).AddSeconds($TimeoutSec); $dlg = [IntPtr]::Zero
while ($dlg -eq [IntPtr]::Zero -and (Get-Date) -lt $end) { $dlg = [SD2]::FindWindow('#32770', $Title); if ($dlg -eq [IntPtr]::Zero) { Start-Sleep -Milliseconds 500 } }
if ($dlg -eq [IntPtr]::Zero) { 'NO DIALOG'; exit 1 }
if ($Cancel) {
    $cb = [SD2]::GetDlgItem($dlg, 2)   # 취소 버튼
    if ($cb -ne [IntPtr]::Zero) { [SD2]::SendMessage($cb, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null }   # BM_CLICK
    else { [SD2]::SendMessage($dlg, 0x0111, [IntPtr]2, [IntPtr]::Zero) | Out-Null }                          # WM_COMMAND IDCANCEL
    $end = (Get-Date).AddSeconds(5)
    while ((Get-Date) -lt $end) { if (-not [SD2]::IsWindow($dlg)) { "cancelled: $Title"; exit 0 }; Start-Sleep -Milliseconds 300 }
    "dialog still open: $Title"; exit 1
}
if (-not $Path) { 'NO PATH (-Path 전체 경로 또는 -Cancel)'; exit 1 }
Start-Sleep -Milliseconds 500   # 창이 막 떴으면 이름 칸이 채워질 때까지 잠깐
# 창이 늦게 그려지면 이름 칸이 아직 없을 수 있어서 5초까지 다시 찾는다
$ed = [SD2]::FileEdit($dlg); $end = (Get-Date).AddSeconds(5)
while ($ed -eq [IntPtr]::Zero -and (Get-Date) -lt $end) { Start-Sleep -Milliseconds 300; $ed = [SD2]::FileEdit($dlg) }
if ($ed -eq [IntPtr]::Zero) { 'NO EDIT'; exit 1 }
$before = [SD2]::Text($ed); "default name: $before"   # 실패하면 이 이름으로 저장됐는지 찾는다
# WM_SETTEXT로 바꾸면 칸에는 보여도 카톡(Qt)·크롬 저장 창은 무시하고 기본 이름으로 저장한다.
# 전부 고른 뒤 EM_REPLACESEL(붙여넣기와 같은 사용자 입력)로 바꾸면 그 경로로 저장된다.
$ok = $false
for ($i = 0; $i -lt 3 -and -not $ok; $i++) {
    [SD2]::SendMessage($ed, 0x00B1, [IntPtr]0, [IntPtr](-1)) | Out-Null   # EM_SETSEL 전부
    [SD2]::SendMessage($ed, 0x00C2, [IntPtr]1, $Path) | Out-Null          # EM_REPLACESEL
    Start-Sleep -Milliseconds 300
    $ok = ([SD2]::Text($ed) -eq $Path)
}
if (-not $ok) { "NAME NOT SET (칸 값: $([SD2]::Text($ed)))"; exit 1 }
[SD2]::SendMessage([SD2]::GetDlgItem($dlg, 1), 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null   # 저장/열기 버튼(BM_CLICK)
$saving = $Title -eq '다른 이름으로 저장'
$end = (Get-Date).AddSeconds([Math]::Max(5, $TimeoutSec))
while ((Get-Date) -lt $end) {
    if ($saving -and (Test-Path -LiteralPath $Path)) { "saved: $Path"; exit 0 }
    # 같은 이름 파일이 있으면 "바꾸시겠습니까?" 확인 창 → 예(id 6). 부른 쪽이 그 경로로 저장하라고 했으니 덮어씀
    $cf = [SD2]::FindWindow('#32770', "$Title 확인")
    if ($cf -ne [IntPtr]::Zero) { [SD2]::SendMessage([SD2]::GetDlgItem($cf, 6), 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null }
    if (-not $saving -and -not [SD2]::IsWindow($dlg)) { "opened: $Path"; exit 0 }
    Start-Sleep -Milliseconds 500
}
if ($saving) { "not found after save: $Path (default name: $before)" } else { "dialog still open: $Path" }
exit 1

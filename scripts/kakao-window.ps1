param([string]$Action = 'list', [string]$Title = '', [int]$X = 0, [int]$Y = 0, [int]$W = 0, [int]$H = 0)
# 카카오톡 PC 창 다루기: list | move | front | min | close
#   list  : 카톡 창(메인·채팅방) 제목과 자리·크기를 한 줄씩 보여 준다.
#   move  : -Title 창을 -X -Y -W -H로 옮긴다.
#   front : -Title 창을 앞으로 가져온다.
#   min   : -Title 창을 최소화한다.
#   close : -Title 창에 닫기 메시지를 보낸다(채팅방 창 닫기용).
# 메인 창('카카오톡')이 트레이에 숨어 있으면 front/move 때 kakao-main.ps1로 먼저 되살린다.
Add-Type -TypeDefinition @'
using System;
using System.Text;
using System.Collections.Generic;
using System.Runtime.InteropServices;
public class KW {
    public delegate bool CB(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool EnumWindows(CB cb, IntPtr l);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint p);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool MoveWindow(IntPtr h, int x, int y, int w, int hh, bool r);
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
    [DllImport("user32.dll")] public static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
    public struct RECT { public int L, T, R, B; }
    public static List<IntPtr> Windows(uint[] pids) {
        var list = new List<IntPtr>();
        EnumWindows((h, l) => { if (IsWindowVisible(h)) { uint p; GetWindowThreadProcessId(h, out p); if (Array.IndexOf(pids, p) >= 0) list.Add(h); } return true; }, IntPtr.Zero);
        return list;
    }
    public static string Text(IntPtr h) { var sb = new StringBuilder(512); GetWindowText(h, sb, 512); return sb.ToString(); }
}
'@
[KW]::SetProcessDPIAware() | Out-Null
$pids = [uint32[]]@((Get-Process KakaoTalkUI -ErrorAction Stop).Id)
$wins = [KW]::Windows($pids) | Where-Object { [KW]::Text($_) -ne '' }
switch ($Action) {
    'list' {
        foreach ($h in $wins) { $r = New-Object KW+RECT; [KW]::GetWindowRect($h, [ref]$r) | Out-Null; "{0} | {1},{2} {3}x{4}" -f [KW]::Text($h), $r.L, $r.T, ($r.R - $r.L), ($r.B - $r.T) }
    }
    default {
        $hw = $wins | Where-Object { [KW]::Text($_) -eq $Title } | Select-Object -First 1
        if (-not $hw -and $Title -eq '카카오톡' -and @('front', 'move') -contains $Action) {
            $mm = ((& (Join-Path $PSScriptRoot 'kakao-main.ps1') | Out-String).Trim() -replace '\s+', ' ')
            $wins = [KW]::Windows($pids) | Where-Object { [KW]::Text($_) -ne '' }
            $hw = $wins | Where-Object { [KW]::Text($_) -eq $Title } | Select-Object -First 1
            if (-not $hw) { "NOT FOUND: $Title ($mm)"; exit 1 }
        }
        if (-not $hw) { "NOT FOUND: $Title"; exit 1 }
        if ($Action -eq 'move') { [KW]::ShowWindow($hw, 9) | Out-Null; [KW]::MoveWindow($hw, $X, $Y, $W, $H, $true) | Out-Null; "moved: $Title" }
        if ($Action -eq 'front') { [KW]::ShowWindow($hw, 9) | Out-Null; [KW]::SetForegroundWindow($hw) | Out-Null; "front: $Title" }
        if ($Action -eq 'close') { [KW]::PostMessage($hw, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero) | Out-Null; "closed: $Title" }
        if ($Action -eq 'min') { [KW]::ShowWindow($hw, 6) | Out-Null; "min: $Title" }
    }
}

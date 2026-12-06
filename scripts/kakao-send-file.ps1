param([Parameter(Mandatory)][string]$Title, [Parameter(Mandatory)][string]$Path)
# 카톡 방 창의 "파일 전송" 버튼을 UIA Invoke → 뜬 파일 열기 창에 경로를 넣고 연다(save-dialog.ps1) → 확인 창의 "N개 전송". 마우스·키보드 안 씀.
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
Add-Type 'using System;using System.Text;using System.Runtime.InteropServices;public class KF{public delegate bool CB(IntPtr h,IntPtr l);[DllImport("user32.dll")]public static extern bool EnumWindows(CB cb,IntPtr l);[DllImport("user32.dll")]public static extern bool IsWindowVisible(IntPtr h);[DllImport("user32.dll")]public static extern IntPtr GetForegroundWindow();[DllImport("user32.dll")]public static extern uint GetWindowThreadProcessId(IntPtr h,out uint p);[DllImport("user32.dll",CharSet=CharSet.Unicode)]public static extern int GetClassName(IntPtr h,StringBuilder s,int n);[DllImport("user32.dll",CharSet=CharSet.Unicode)]public static extern int GetWindowText(IntPtr h,StringBuilder s,int n);public static IntPtr Find(string t){IntPtr r=IntPtr.Zero;EnumWindows((h,l)=>{var sb=new StringBuilder(256);GetWindowText(h,sb,256);if(IsWindowVisible(h)&&sb.ToString()==t)r=h;return true;},IntPtr.Zero);return r;}
public static string Dialogs(uint pid){var o=new StringBuilder();EnumWindows((h,l)=>{uint p;GetWindowThreadProcessId(h,out p);var c=new StringBuilder(64);GetClassName(h,c,64);var t=new StringBuilder(256);GetWindowText(h,t,256);if(p==pid&&IsWindowVisible(h)&&c.ToString()=="#32770")o.Append(t.ToString()+"\n");return true;},IntPtr.Zero);return o.ToString();}}'
if (-not (Test-Path -LiteralPath $Path)) { "no file: $Path"; exit 1 }
$h = [KF]::Find($Title); if ($h -eq [IntPtr]::Zero) { "room window '$Title' not open"; exit 1 }
$root = [System.Windows.Automation.AutomationElement]::FromHandle($h)
$btn = $root.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition) | Where-Object { $_.Current.Name -eq '파일 전송' } | Select-Object -First 1
if (-not $btn) { 'no 파일 전송 button'; exit 1 }
$kpid = 0; [KF]::GetWindowThreadProcessId($h, [ref]$kpid) | Out-Null
# Invoke는 창이 닫힐 때까지 안 돌아올 수 있어서 따로 돌린다
$job = Start-Job -ScriptBlock { param($hw) Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes
  $r = [System.Windows.Automation.AutomationElement]::FromHandle([IntPtr][long]$hw)
  $b = $r.FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition) | Where-Object { $_.Current.Name -eq '파일 전송' } | Select-Object -First 1
  $b.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke() } -ArgumentList ([long]$h)
$dlg = ''
foreach ($i in 1..20) { Start-Sleep -Milliseconds 500; $dlg = ([KF]::Dialogs($kpid)).Trim(); if ($dlg) { break } }
if (-not $dlg) { 'no file dialog appeared'; Remove-Job $job -Force; exit 1 }
"dialog: $dlg"
& (Join-Path $PSScriptRoot 'save-dialog.ps1') -Title ($dlg -split "`n")[0] -Path $Path -TimeoutSec 10
Start-Sleep -Seconds 2
Remove-Job $job -Force -ErrorAction SilentlyContinue
"after: dialogs now [" + ([KF]::Dialogs($kpid)).Trim() + "]"
# 카톡이 "파일 전송" 확인 창을 띄움 → "N개 전송" 버튼 Invoke
$c = [IntPtr]::Zero; foreach ($i in 1..10) { $c = [KF]::Find('파일 전송'); if ($c -ne [IntPtr]::Zero) { break }; Start-Sleep -Milliseconds 500 }
if ($c -eq [IntPtr]::Zero) { 'no 파일 전송 confirm window'; exit 1 }
$ca = [System.Windows.Automation.AutomationElement]::FromHandle($c).FindAll([System.Windows.Automation.TreeScope]::Descendants, [System.Windows.Automation.Condition]::TrueCondition)
"confirm: " + (($ca | Where-Object { $_.Current.ClassName -like 'BaseText*' } | ForEach-Object { $_.Current.Name }) -join ' ')
$ok = $ca | Where-Object { $_.Current.Name -match '개 전송$' } | Select-Object -First 1
$ok.GetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern).Invoke()
"sent (upload may take a while for big files)"

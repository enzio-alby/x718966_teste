Add-Type @"
using System;using System.Runtime.InteropServices;
public class WTS{
 [DllImport("wtsapi32.dll")] public static extern bool WTSEnumerateSessions(IntPtr h,int r,int v,out IntPtr p,out int c);
 [DllImport("wtsapi32.dll",EntryPoint="WTSQuerySessionInformationW",CharSet=CharSet.Unicode)] public static extern bool WTSQuerySessionInformation(IntPtr h,int id,int cls,out IntPtr buf,out int len);
 [DllImport("wtsapi32.dll")] public static extern void WTSFreeMemory(IntPtr p);
}
"@
$M=[Runtime.InteropServices.Marshal]
$h=[IntPtr]::Zero;$p=[IntPtr]::Zero;$n=0
[void][WTS]::WTSEnumerateSessions($h,0,1,[ref]$p,[ref]$n)
$sz=[IntPtr]::Size*3
function Info($id,$cls){$b=[IntPtr]::Zero;$l=0
  if(-not [WTS]::WTSQuerySessionInformation($h,$id,$cls,[ref]$b,[ref]$l)){return $null}
  if($cls -eq 14){
    $f=$M::ReadInt32($b)
    $r= if($f -eq 2){ "{0}.{1}.{2}.{3}" -f $M::ReadByte($b,6),$M::ReadByte($b,7),$M::ReadByte($b,8),$M::ReadByte($b,9) } else { "" }
  } else { $r=$M::PtrToStringUni($b) }
  [WTS]::WTSFreeMemory($b);$r }
function Nz($v){ if([string]::IsNullOrEmpty($v)){"-"}else{$v -replace "\s","_"} }
$estado=@{0="Ativa";1="Conectada";4="Desconectada"}
$sess=@{}; Get-Process | ForEach-Object { $sess[$_.Id]=$_.SessionId }
$mem=@{}; $cpu=@{}; $ncpu=[Environment]::ProcessorCount;
Get-CimInstance Win32_PerfFormattedData_PerfProc_Process | Where-Object { $_.Name -ne '_Total' -and $_.Name -ne 'Idle' } | ForEach-Object { $s=$sess[[int]$_.IDProcess]; if($null -ne $s){ $mem[$s]+=[double]$_.WorkingSetPrivate } };
# CPU: duas leituras dos contadores brutos com 1 s de intervalo (a classe "Formatted" devolve 0 quando o script abre e fecha)
$r1=Get-CimInstance Win32_PerfRawData_PerfProc_Process | Where-Object { $_.Name -ne '_Total' -and $_.Name -ne 'Idle' }
Start-Sleep -Milliseconds 1000
$r2=Get-CimInstance Win32_PerfRawData_PerfProc_Process | Where-Object { $_.Name -ne '_Total' -and $_.Name -ne 'Idle' }
$t1=@{}; foreach($x in $r1){ $t1[[int]$x.IDProcess]=$x }
foreach($y in $r2){ $x=$t1[[int]$y.IDProcess]; if($x){ $dt=$y.Timestamp_Sys100NS-$x.Timestamp_Sys100NS; $s=$sess[[int]$y.IDProcess]; if($dt -gt 0 -and $null -ne $s){ $cpu[$s]+=($y.PercentProcessorTime-$x.PercentProcessorTime)/$dt*100 } } };
$out=@()
for($i=0;$i -lt $n;$i++){
  $b=[IntPtr]($p.ToInt64()+$i*$sz)
  $id=$M::ReadInt32($b);$st=$M::ReadInt32($b,[IntPtr]::Size*2)
  $u=Info $id 5
  if([string]::IsNullOrEmpty($u)){continue}
  $out+=[pscustomobject]@{sessao=$id;usuario=(Nz $u);estado=$(if($estado.ContainsKey($st)){$estado[$st]}else{"Outro"});computador=(Nz (Info $id 10));ip=(Nz (Info $id 14));memoria_mb=[math]::Round($mem[$id]/1MB);cpu_pct=[math]::Round($cpu[$id]/$ncpu,1)}
}
[WTS]::WTSFreeMemory($p)
if($out.Count -eq 0){"[]"}else{ConvertTo-Json -InputObject @($out) -Compress}
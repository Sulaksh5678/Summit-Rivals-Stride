$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[System.Windows.Forms.Application]::EnableVisualStyles()
$root = $PSScriptRoot
$catalog = Get-Content (Join-Path $root 'Assets\catalog.json') -Raw | ConvertFrom-Json
$cars = @($catalog.Cars | Where-Object Available)
$maps = @($catalog.Maps)
$settingsDir = Join-Path $env:LOCALAPPDATA 'SummitRivalsStride'
$settingsPath = Join-Path $settingsDir 'settings.json'
$prefs = $null
if(Test-Path $settingsPath){try {$prefs=Get-Content $settingsPath -Raw | ConvertFrom-Json}catch{}}
$form = New-Object Windows.Forms.Form
$form.Text = 'SUMMIT RIVALS  /  STRIDE RACING'
$form.ClientSize = New-Object Drawing.Size(920,570)
$form.StartPosition = 'CenterScreen'
$form.BackColor = [Drawing.Color]::FromArgb(12,19,30)
$form.ForeColor = [Drawing.Color]::White
$form.FormBorderStyle = 'FixedSingle';$form.MaximizeBox=$false
function Label($text,$x,$y,$w,$h,$size,$color){
 $l=New-Object Windows.Forms.Label;$l.Text=$text;$l.Location=New-Object Drawing.Point($x,$y);$l.Size=New-Object Drawing.Size($w,$h);$l.ForeColor=$color;$l.Font=New-Object Drawing.Font('Segoe UI',$size);$form.Controls.Add($l);return $l
}
$accent=[Drawing.Color]::FromArgb(61,216,240);$white=[Drawing.Color]::White;$muted=[Drawing.Color]::FromArgb(154,172,195)
$null=Label 'SUMMIT RIVALS' 28 16 470 47 27 $white
$null=Label 'NATIVE STRIDE  /  MIGRATION BUILD' 30 66 500 24 10 $accent
$null=Label '01   GARAGE' 32 114 380 25 12 $accent
$null=Label '02   COURSE' 32 193 380 25 12 $accent
$null=Label '03   GRAPHICS' 32 272 380 25 12 $accent
function Combo($x,$y,$w,$items,$index){
 $c=New-Object Windows.Forms.ComboBox;$c.DropDownStyle='DropDownList';$c.Location=New-Object Drawing.Point($x,$y);$c.Size=New-Object Drawing.Size($w,34);$c.Font=New-Object Drawing.Font('Segoe UI',12);$c.BackColor=[Drawing.Color]::FromArgb(33,48,65);$c.ForeColor=$white
 foreach($i in $items){[void]$c.Items.Add($i)};$c.SelectedIndex=[Math]::Max(0,[Math]::Min($index,$c.Items.Count-1));$form.Controls.Add($c);return $c
}
$carIndex=0;for($i=0;$i -lt $cars.Count;$i++){if($cars[$i].Id -eq 6){$carIndex=$i};if($prefs -and $cars[$i].Id -eq $prefs.car){$carIndex=$i}}
$mapIndex=14;if($prefs){$mapIndex=[int]$prefs.map}
$car=Combo 32 144 415 @($cars | ForEach-Object { "$($_.Brand)  /  $($_.Name)" }) $carIndex
$map=Combo 32 222 415 @($maps | ForEach-Object { $_.Name }) $mapIndex
$qIndex=2;if($prefs){$qIndex=[int]$prefs.quality}
$quality=Combo 32 302 415 @('LOW / 540p','MEDIUM / 720p','HIGH / 1080p','ULTRA / 1440p','EXTREME / 2160p') $qIndex
$null=Label 'FPS LIMIT' 32 353 130 22 10 $muted
$null=Label 'OPPONENTS' 182 353 130 22 10 $muted
$null=Label 'CIRCUIT LAPS' 332 353 130 22 10 $muted
$fpsValues=@(30,60,90,120,144,0);$fIndex=3;if($prefs){$fIndex=[Array]::IndexOf($fpsValues,[int]$prefs.fps);if($fIndex -lt 0){$fIndex=3}}
$fps=Combo 32 380 130 @('30','60','90','120','144','Unlimited') $fIndex
$oIndex=3;if($prefs){$oIndex=[int]$prefs.opponents}
$opponents=Combo 182 380 130 @('0','1','2','3') $oIndex
$lIndex=1;if($prefs){$lIndex=[int]$prefs.laps-1}
$laps=Combo 332 380 115 @('1','2','3','4','5') $lIndex
$vsync=New-Object Windows.Forms.CheckBox;$vsync.Text='VSync';$vsync.Location=New-Object Drawing.Point(32,426);$vsync.Size=New-Object Drawing.Size(125,28);if($prefs){$vsync.Checked=[bool]$prefs.vsync};$form.Controls.Add($vsync)
$picture=New-Object Windows.Forms.PictureBox;$picture.Location=New-Object Drawing.Point(479,112);$picture.Size=New-Object Drawing.Size(408,218);$picture.SizeMode='Zoom';$picture.BackColor=[Drawing.Color]::FromArgb(21,31,45)
$img=Join-Path $root 'Assets\UI\garage.jpg';if(Test-Path $img){$picture.Image=[Drawing.Image]::FromFile($img)};$form.Controls.Add($picture)
$info=Label '' 479 341 408 110 12 $white
$update={ $c=$cars[$car.SelectedIndex];$m=$maps[$map.SelectedIndex];$info.Text="$($c.Name)  /  $($c.Brand)`r`n$([Math]::Round($c.TopSpeed*3.6)) km/h catalog maximum`r`n$($m.Theme)  |  $([Math]::Round($m.Length)) m`r`n12 original mesh cars  /  17 courses" }
$car.Add_SelectedIndexChanged($update);$map.Add_SelectedIndexChanged($update);&$update
$run=New-Object Windows.Forms.Button;$run.Text='START RACE  >>';$run.Font=New-Object Drawing.Font('Segoe UI',14,[Drawing.FontStyle]::Bold);$run.Location=New-Object Drawing.Point(32,476);$run.Size=New-Object Drawing.Size(855,63);$run.FlatStyle='Flat';$run.BackColor=$accent;$run.ForeColor=[Drawing.Color]::FromArgb(8,15,22);$form.Controls.Add($run)
$run.Add_Click({
  $c=$cars[$car.SelectedIndex];$m=$maps[$map.SelectedIndex];$f=$fpsValues[$fps.SelectedIndex];$q=$quality.SelectedIndex;$o=$opponents.SelectedIndex;$l=$laps.SelectedIndex+1
  [void](New-Item -ItemType Directory -Force $settingsDir);@{car=$c.Id;map=$m.Id;quality=$q;fps=$f;opponents=$o;laps=$l;vsync=$vsync.Checked}|ConvertTo-Json|Set-Content -Encoding UTF8 $settingsPath
  $arguments=@('--car',$c.Id,'--map',$m.Id,'--quality',$q,'--fps',$f,'--opponents',$o,'--laps',$l);if($vsync.Checked){$arguments+='--vsync'}
  $exe=Join-Path $root 'Release-Windows\SummitRivals.exe';$form.Hide()
  try {$p=Start-Process -FilePath $exe -ArgumentList $arguments -WorkingDirectory (Split-Path $exe) -RedirectStandardOutput (Join-Path $root 'race-log.txt') -RedirectStandardError (Join-Path $root 'race-errors.txt') -PassThru -Wait;if($p.ExitCode -ne 0){[void][Windows.Forms.MessageBox]::Show("Race exited with code $($p.ExitCode). See race-errors.txt and race-log.txt.",'Race diagnostic')}}finally{$form.Show()}
})
[void]$form.ShowDialog();if($picture.Image){$picture.Image.Dispose()};$form.Dispose()

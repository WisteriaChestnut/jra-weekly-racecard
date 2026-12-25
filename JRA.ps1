param([switch]$Fetch)
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
$configPath = Join-Path $PSScriptRoot 'settings.json'
$logPath = Join-Path $PSScriptRoot 'last-run.txt'
$taskName = 'JRA出马表-' + [Environment]::UserName
$dayNames = @('星期日','星期一','星期二','星期三','星期四','星期五','星期六')
$raceFields = @('レース日','競馬場','レース番号','レース名','距離','枠番','馬番','馬名','馬齢','騎手','厩舎','父名','母名','母父名')
$columns = @('比赛日期','赛马场','场次','比赛名称','距离米','枠号','马号','马名','性别年龄','骑师','练马师','父','母','母父')
$hitColumns = @('命中父','命中母父','命中马主','命中生产者')

function Read-Settings {
    if (Test-Path -LiteralPath $configPath) {
        return Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json
    }
    return [pscustomobject]@{
        Horses = "ベンバトル|ゴールドシップ|ダノンバラード|ロージズインメイ|ジョーカプチーノ|ウインブライト|ダノンザキッド|ローレルリバー|ウインカーネリアン|アイルハヴアナザー|コンデュイット|ダノンシャンティ".Split('|')
        Organizations = @('サラブレッドクラブ・ラフィアン','ブルースターズファーム','ビッグレッドファーム')
        Folder = Join-Path $PSScriptRoot 'CSV'
        Day = 5
        Time = '19:00'
    }
}

function Clean-Names($names) {
    $names | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ } | Select-Object -Unique
}

function Fetch-Csv($settings) {
    $roles = @('father_name','bms_name','owner_name','farm_name')
    $records = @{}
    $requests = 0
    $matched = 0
    
    for ($roleIndex = 0; $roleIndex -lt $roles.Count; $roleIndex++) {
        $names = if ($roleIndex -lt 2) { $settings.Horses } else { $settings.Organizations }
        foreach ($name in (Clean-Names $names)) {
            $queryName = if ($name -eq 'サラブレッドクラブ・ラフィアン' -and $roleIndex -ge 2) { 'ラフィアン' } else { $name }
            $word = [Uri]::EscapeDataString($queryName)
            $url = "https://southzone.sakura.ne.jp/jra/search.php?where=$($roles[$roleIndex])&where_text=$word&search_type=in&output_type=deba&output_format=csv"
            $requests++
            for ($attempt = 0; ; $attempt++) {
                try {
                    $request = [Net.HttpWebRequest]::Create($url)
                    $request.UserAgent = 'JRA Weekly CSV/1.0'
                    $request.Timeout = 25000
                    $request.ReadWriteTimeout = 25000
                    $response = $request.GetResponse()
                    try {
                        if ($response.ContentType -notmatch 'jra_syutuba\.csv') { throw "网站未返回出马表 CSV：$name" }
                        $stream = $response.GetResponseStream()
                        try {
                            $buffer = New-Object IO.MemoryStream
                            try { $stream.CopyTo($buffer); $bytes = $buffer.ToArray() } finally { $buffer.Dispose() }
                        } finally { $stream.Dispose() }
                    } finally { $response.Dispose() }
                    break
                } catch {
                    if ($attempt -ge 2) { throw }
                    Start-Sleep -Seconds ($attempt + 1)
                }
            }
            try { $csv = [Text.UTF8Encoding]::new($false, $true).GetString($bytes) }
            catch { $csv = [Text.Encoding]::GetEncoding(932).GetString($bytes) }
            $csv = $csv.TrimStart([char]0xFEFF)
            if (($csv -split '\r?\n', 2)[0] -cne ($raceFields -join ',')) { throw "网站的 CSV 字段有变化：$name" }
            foreach ($row in ($csv | ConvertFrom-Csv)) {
                $matched++
                if ($row.'レース日' -notmatch '^\d{4}-\d{2}-\d{2}$' -or
                    $row.'レース番号' -notmatch '^\d+$' -or !$row.'競馬場' -or !$row.'馬名') {
                    throw "网站返回了不完整的出马记录：$name"
                }
                $key = @($row.'レース日',$row.'競馬場',$row.'レース番号',$row.'馬名') -join [char]31
                if (!$records.ContainsKey($key)) {
                    $records[$key] = @{
                        Row = $row
                        Hits = @{
                            0 = [Collections.Generic.HashSet[string]]::new()
                            1 = [Collections.Generic.HashSet[string]]::new()
                            2 = [Collections.Generic.HashSet[string]]::new()
                            3 = [Collections.Generic.HashSet[string]]::new()
                        }
                        Urls = [Collections.Generic.HashSet[string]]::new()
                    }
                }
                $entry = $records[$key]
                [void]$entry.Hits[$roleIndex].Add($name)
                [void]$entry.Urls.Add($url)
            }
        }
    }
    if (!$requests) { throw '请至少填写一个查询名称。' }

    $ordered = [Collections.Generic.SortedDictionary[string,object]]::new([StringComparer]::Ordinal)
    foreach ($entry in $records.Values) {
        $row = $entry.Row
        $number = if ($row.'馬番' -match '^\d+$') { [int]$row.'馬番' } else { 999 }
        $sortKey = '{0}|{1}|{2:D3}|{3:D3}|{4}' -f $row.'レース日',$row.'競馬場',([int]$row.'レース番号'),$number,$row.'馬名'
        $ordered.Add($sortKey, $entry)
    }

    $folder = [IO.Directory]::CreateDirectory($settings.Folder).FullName
    $dates = @($records.Values | ForEach-Object { $_.Row.'レース日' } | Sort-Object -Unique)
    $period = if (!$dates.Count) { (Get-Date -Format 'yyyy-MM-dd') + '_无命中' }
        elseif ($dates.Count -eq 1) { $dates[0] }
        else { $dates[0] + '_' + $dates[-1] }
    $target = Join-Path $folder "JRA_出马表_$period.csv"
    $temp = Join-Path $folder ('.' + [guid]::NewGuid() + '.tmp')
    try {
        if ($records.Count) {
            $ordered.Values | ForEach-Object {
                $entry = $_
                $fields = [ordered]@{}
                for ($i = 0; $i -lt $columns.Count; $i++) {
                    $value = $entry.Row.($raceFields[$i])
                    $fields[$columns[$i]] = if ($value -ne '-') { $value } else { '' }
                }
                for ($i = 0; $i -lt $hitColumns.Count; $i++) {
                    $fields[$hitColumns[$i]] = ($entry.Hits[$i] | Sort-Object) -join ' | '
                }
                $fields['来源查询链接'] = ($entry.Urls | Sort-Object) -join ' | '
                [pscustomobject]$fields
            } | Export-Csv -LiteralPath $temp -NoTypeInformation -Encoding UTF8
        } else {
            ($columns + $hitColumns + '来源查询链接') -join ',' | Set-Content -LiteralPath $temp -Encoding UTF8
        }
        if ([IO.File]::Exists($target)) { [IO.File]::Replace($temp, $target, [NullString]::Value) }
        else { [IO.File]::Move($temp, $target) }
    } finally {
        if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) }
    }
    return "完成：$requests 项查询，$matched 条命中，去重后 $($records.Count) 条。" + [Environment]::NewLine + $target
}

if ($Fetch) {
    try {
        $result = Fetch-Csv (Read-Settings)
        "$(Get-Date -Format 'yyyy-MM-dd HH:mm') $result" | Set-Content -LiteralPath $logPath -Encoding UTF8
    } catch {
        "$(Get-Date -Format 'yyyy-MM-dd HH:mm') 获取失败：$($_.Exception.Message)" | Set-Content -LiteralPath $logPath -Encoding UTF8
        [Console]::Error.WriteLine($_.ScriptStackTrace)
        exit 1
    }
    exit 0
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()
$settings = Read-Settings
$form = New-Object Windows.Forms.Form
$form.Text = 'JRA 每周出马表'
$form.StartPosition = 'CenterScreen'
$form.ClientSize = [Drawing.Size]::new(760,565)
$form.FormBorderStyle = 'FixedDialog'
$form.MaximizeBox = $false
$form.Font = [Drawing.Font]::new('Microsoft YaHei UI',10)

function Place($control, $x, $y, $width, $height) {
    $control.SetBounds($x,$y,$width,$height)
    $form.Controls.Add($control)
    return $control
}
function Label($text,$x,$y,$width) {
    $control = Place (New-Object Windows.Forms.Label) $x $y $width 24
    $control.Text = $text
}
function Button($text,$x,$y,$width) {
    $control = Place (New-Object Windows.Forms.Button) $x $y $width 32
    $control.Text = $text
    return $control
}
function TextBox($x,$y,$width,$height) {
    $control = New-Object Windows.Forms.TextBox
    if ($height -gt 28) {
        $control.Multiline = $true
        $control.ScrollBars = 'Vertical'
    }
    return Place $control $x $y $width $height
}

Label '马名（分别查询父、母父，每行一个日文名）' 20 16 365
Label '机构（分别查询马主、生产者，每行一个日文名）' 390 16 360
$horseBox = TextBox 20 44 350 255
$orgBox = TextBox 390 44 350 255
$horseBox.Lines = [string[]]$settings.Horses
$orgBox.Lines = [string[]]$settings.Organizations
Label 'CSV 保存位置' 20 314 150
$folderBox = TextBox 20 341 560 26
$folderBox.Text = $settings.Folder
$browse = Button '选择文件夹' 592 337 148
Label '每周运行（电脑本地时间）' 20 390 230
$day = Place (New-Object Windows.Forms.ComboBox) 238 386 120 27
$day.DropDownStyle = 'DropDownList'
$day.Items.AddRange([object[]]$dayNames)
$day.SelectedIndex = $settings.Day
$timeBox = TextBox 370 387 74 26
$timeBox.Text = $settings.Time
$schedule = Button '启用 / 更新定时' 460 382 151
$disable = Button '停用定时' 622 382 118
$run = Button '立即获取' 20 433 125
$save = Button '保存设置' 156 433 125
$open = Button '打开 CSV 文件夹' 292 433 168
$status = TextBox 20 478 720 71
$status.ReadOnly = $true

function Get-Status {
    $task = Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
    $line = if ($task) {
        $next = (Get-ScheduledTaskInfo -InputObject $task).NextRunTime
        if ($next.Year -gt 2000) { "每周定时已启用，下次运行：$($next.ToString('yyyy-MM-dd HH:mm'))" }
        else { '每周定时已启用。' }
    } else { '每周定时尚未启用。' }
    if (Test-Path -LiteralPath $logPath) {
        $line += [Environment]::NewLine + (Get-Content -LiteralPath $logPath -Raw -Encoding UTF8).Trim()
    }
    $status.Text = $line
}

function Save-Settings {
    $horses = @(Clean-Names $horseBox.Lines)
    $orgs = @(Clean-Names $orgBox.Lines)
    if (!$horses.Count -and !$orgs.Count) { throw '请至少填写一个查询名称。' }
    if ($timeBox.Text -notmatch '^([01]\d|2[0-3]):[0-5]\d$') { throw '请按 HH:mm 格式输入时间，例如 19:00。' }
    if (![IO.Path]::IsPathRooted($folderBox.Text.Trim())) { throw '请填写 CSV 文件夹的完整路径。' }
    $newSettings = [ordered]@{
        Horses = $horses
        Organizations = $orgs
        Folder = [IO.Path]::GetFullPath($folderBox.Text.Trim())
        Day = $day.SelectedIndex
        Time = $timeBox.Text
    }
    $newSettings | ConvertTo-Json | Set-Content -LiteralPath $configPath -Encoding UTF8
    return $newSettings
}

$psExe = Join-Path $PSHOME 'powershell.exe'
$workerArgs = '-NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -File "' + $PSCommandPath + '" -Fetch'
$timer = New-Object Windows.Forms.Timer
$timer.Interval = 500
$timer.Add_Tick({
    if ($script:worker.HasExited) {
        $timer.Stop()
        $script:worker.Dispose()
        $run.Enabled = $true
        Get-Status
    }
})

$browse.Add_Click({
    $choice = New-Object Windows.Forms.FolderBrowserDialog
    try {
        if ($choice.ShowDialog($form) -eq 'OK') { $folderBox.Text = $choice.SelectedPath }
    } finally { $choice.Dispose() }
})
$save.Add_Click({
    try { $null = Save-Settings; $status.Text = '名单和保存位置已保存。修改定时时间后请点击“启用 / 更新定时”。' }
    catch { $status.Text = $_.Exception.Message }
})
$run.Add_Click({
    try {
        $null = Save-Settings
        $script:worker = Start-Process -FilePath $psExe -ArgumentList $workerArgs -WindowStyle Hidden -PassThru
        $run.Enabled = $false
        $status.Text = '正在获取出马表，请稍候。'
        $timer.Start()
    } catch { $status.Text = $_.Exception.Message }
})
$open.Add_Click({
    try {
        $folder = [IO.Directory]::CreateDirectory($folderBox.Text.Trim()).FullName
        Start-Process -FilePath explorer.exe -ArgumentList ('"' + $folder + '"')
    } catch { $status.Text = $_.Exception.Message }
})
$schedule.Add_Click({
    try {
        $prefs = Save-Settings
        $user = [Security.Principal.WindowsIdentity]::GetCurrent().Name
        $action = New-ScheduledTaskAction -Execute $psExe -Argument $workerArgs
        $when = [datetime]::Today.Add([TimeSpan]::Parse($prefs.Time))
        $trigger = New-ScheduledTaskTrigger -Weekly -DaysOfWeek ([DayOfWeek]$prefs.Day) -At $when
        $principal = New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
        $options = New-ScheduledTaskSettingsSet -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 20)
        $null = Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Principal $principal -Settings $options -Force
        Get-Status
    } catch { $status.Text = $_.Exception.Message }
})
$disable.Add_Click({
    try {
        if (Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue) {
            Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
        }
        Get-Status
    } catch { $status.Text = $_.Exception.Message }
})

Get-Status
[void]$form.ShowDialog()
$timer.Dispose()


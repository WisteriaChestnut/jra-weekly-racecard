param([switch]$Fetch)
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
. (Join-Path $PSScriptRoot 'Lineage.ps1')
$configPath = Join-Path $PSScriptRoot 'settings.json'
$logPath = Join-Path $PSScriptRoot 'last-run.txt'
$taskName = 'JRA出马表-' + [Environment]::UserName
$dayNames = @('星期日','星期一','星期二','星期三','星期四','星期五','星期六')
$raceFields = @('レース日','競馬場','レース番号','レース名','距離','枠番','馬番','馬名','馬齢','騎手','厩舎','父名','母名','母父名')
$columns = @('比赛日期','赛马场','场次','比赛名称','距离米','枠号','马号','马名','性别年龄','骑师','练马师','父','母','母父')
$hitColumns = @('命中父','命中母父','命中马主','命中生产者')
$lineageColumns = @('命中牝系始祖','相隔代数','母链','血统来源链接')

function Read-Settings {
    if (Test-Path -LiteralPath $configPath) {
        return Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json
    }
    return [pscustomobject]@{
        Horses = "ベンバトル|ゴールドシップ|ダノンバラード|ロージズインメイ|ジョーカプチーノ|ウインブライト|ダノンザキッド|ローレルリバー|ウインカーネリアン|アイルハヴアナザー|コンデュイット|ダノンシャンティ".Split('|')
        Organizations = @('サラブレッドクラブ・ラフィアン','ブルースターズファーム','ビッグレッドファーム')
        LineageRoots = @()
        Folder = Join-Path $PSScriptRoot 'CSV'
        Day = 5
        Time = '19:00'
    }
}

function Clean-Names($names) {
    $names | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ } | Select-Object -Unique
}

function Fetch-Csv($settings) {
    $roles = @('father_name','bms_name','owner_name','farm_name','horse_name')
    $records = @{}
    $requests = 0
    $unconfirmed = 0
    $rootInputs = @(Clean-Names $settings.LineageRoots)
    $lineageFailures = [Collections.Generic.List[string]]::new()
    $candidateGroups = @(Get-LineageCandidates $rootInputs $lineageFailures | Group-Object -Property Name -CaseSensitive)
    $lineageByName = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    foreach ($group in $candidateGroups) { $lineageByName.Add($group.Name,$group.Group) }
    
    for ($roleIndex = 0; $roleIndex -lt $roles.Count; $roleIndex++) {
        $names = switch ($roles[$roleIndex]) {
            'father_name' { $settings.Horses }
            'bms_name' { $settings.Horses }
            'owner_name' { $settings.Organizations }
            'farm_name' { $settings.Organizations }
            'horse_name' { $lineageByName.Keys }
        }
        foreach ($name in (Clean-Names $names)) {
            $queryName = if ($name -eq 'サラブレッドクラブ・ラフィアン' -and $roleIndex -ge 2) { 'ラフィアン' } else { $name }
            $word = [Uri]::EscapeDataString($queryName)
            $comparison = if ($roleIndex -eq 4) { 'eq' } else { 'in' }
            $url = "https://southzone.sakura.ne.jp/jra/search.php?where=$($roles[$roleIndex])&where_text=$word&search_type=$comparison&output_type=deba&output_format=csv"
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
                $lineageHits = @()
                if ($roleIndex -eq 4) {
                    $lineageHits = @($lineageByName[$name] | Where-Object {
                        $_.Name -ceq $row.'馬名' -and $_.Mother -ceq $row.'母名'
                    })
                    if (!$lineageHits.Count) { $unconfirmed++; continue }
                }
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
                        Lineages = @()
                        Urls = [Collections.Generic.HashSet[string]]::new()
                    }
                }
                $entry = $records[$key]
                if ($roleIndex -eq 4) { $entry.Lineages += $lineageHits }
                else { [void]$entry.Hits[$roleIndex].Add($name) }
                [void]$entry.Urls.Add($url)
            }
        }
    }
    if (!$requests -and !$rootInputs.Count) { throw '请至少填写一个查询名称。' }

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
    $suffix = if ($lineageFailures.Count) { '_部分结果' } else { '' }
    $target = Join-Path $folder "JRA_出马表_$period$suffix.csv"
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
                $lineage = @($entry.Lineages | Sort-Object Root, Depth, Chain -Unique)
                $fields[$lineageColumns[0]] = ($lineage | ForEach-Object { $_.Root }) -join ' | '
                $fields[$lineageColumns[1]] = ($lineage | ForEach-Object { $_.Depth }) -join ' | '
                $fields[$lineageColumns[2]] = ($lineage | ForEach-Object { $_.Chain }) -join ' | '
                $fields[$lineageColumns[3]] = ($lineage | ForEach-Object { $_.Source } | Sort-Object -Unique) -join ' | '
                $fields['来源查询链接'] = ($entry.Urls | Sort-Object) -join ' | '
                [pscustomobject]$fields
            } | Export-Csv -LiteralPath $temp -NoTypeInformation -Encoding UTF8
        } else {
            ($columns + $hitColumns + $lineageColumns + '来源查询链接') -join ',' | Set-Content -LiteralPath $temp -Encoding UTF8
        }
        if ([IO.File]::Exists($target)) { [IO.File]::Replace($temp, $target, [NullString]::Value) }
        else { [IO.File]::Move($temp, $target) }
    } finally {
        if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) }
    }
    $lineageCount = @($records.Values | Where-Object { $_.Lineages.Count }).Count
    $notice = if ($unconfirmed) { "另有 $unconfirmed 条同名记录未通过母名核对。" } else { '' }
    $outcome = if ($lineageFailures.Count) { "部分完成（$($lineageFailures.Count) 个牝系分支未能读取）" } else { '完成' }
    $lines = @(
        "${outcome}：$requests 项出马查询，去重后 $($records.Count) 条。牝系候选 $($lineageByName.Count) 匹，出马 $lineageCount 条。$notice"
        $target
    )
    if ($lineageFailures.Count) { $lines += $lineageFailures.ToArray() }
    return $lines -join [Environment]::NewLine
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
$horseBox = TextBox 20 44 350 179
$orgBox = TextBox 390 44 350 179
$horseBox.Lines = [string[]]$settings.Horses
$orgBox.Lines = [string[]]$settings.Organizations
Label '牝系始祖（选填，每行一个日文名或 netkeiba 档案链接）' 20 232 720
$lineageBox = TextBox 20 257 720 46
$lineageBox.Lines = [string[]]@($settings.LineageRoots | Where-Object { $_ })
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
    $lineages = @(Clean-Names $lineageBox.Lines)
    if (!$horses.Count -and !$orgs.Count -and !$lineages.Count) { throw '请至少填写一个查询名称。' }
    if ($timeBox.Text -notmatch '^([01]\d|2[0-3]):[0-5]\d$') { throw '请按 HH:mm 格式输入时间，例如 19:00。' }
    if (![IO.Path]::IsPathRooted($folderBox.Text.Trim())) { throw '请填写 CSV 文件夹的完整路径。' }
    $newSettings = [ordered]@{
        Horses = $horses
        Organizations = $orgs
        LineageRoots = $lineages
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


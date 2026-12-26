Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()
$settings = Read-Settings
$form = [Windows.Forms.Form]::new()
$form.Text = 'JRA 每周出马表'
$form.StartPosition = 'CenterScreen'
$form.ClientSize = [Drawing.Size]::new(820,580)
$form.FormBorderStyle = 'FixedDialog'
$form.MaximizeBox = $false
$form.Font = [Drawing.Font]::new('Microsoft YaHei UI',10)
$form.BackColor = [Drawing.Color]::FromArgb(246,248,252)
$muted = [Drawing.Color]::FromArgb(91,104,123)
$tips = [Windows.Forms.ToolTip]::new()
$tips.AutoPopDelay = 15000
$tips.InitialDelay = 400

function Place($control, $parent, $x, $y, $width, $height) {
    $control.SetBounds($x,$y,$width,$height)
    $parent.Controls.Add($control)
    return $control
}
function Label($parent,$text,$x,$y,$width,$height=24) {
    $control=Place ([Windows.Forms.Label]::new()) $parent $x $y $width $height
    $control.Text=$text
    return $control
}
function Action($parent,$text,$x,$y,$width,$height=31) {
    $button=Place ([Windows.Forms.Button]::new()) $parent $x $y $width $height
    $button.Text=$text
    return $button
}
function InputBox($parent,$x,$y,$width,$height,[bool]$multiline=$false) {
    $box=[Windows.Forms.TextBox]::new()
    if ($multiline) {
        $box.Multiline=$true
        $box.ScrollBars='Vertical'
    }
    return Place $box $parent $x $y $width $height
}
function Section($text,$x,$y,$width,$height) {
    $group=Place ([Windows.Forms.GroupBox]::new()) $form $x $y $width $height
    $group.Text=$text
    return $group
}

$query=Section '① 查询条件' 16 10 788 232
$rule=Label $query '同一栏多行、不同栏之间均为「或」。任一条件命中即收录，空栏不参与。' 16 22 610
$rule.ForeColor=$muted
$restoreDefaults=Action $query '恢复默认名单' 645 17 123 27
$searchBoxes=@{}
$fieldTitles=@{}
$searches=Get-SearchSettings $settings
$colorMenu=[Windows.Forms.ContextMenuStrip]::new()
$i=0
foreach ($role in $searchLabels.Keys) {
    $x=16+192*($i%4)
    $y=49+82*[Math]::Floor($i/4)
    $fieldTitles[$role]=Label $query $searchLabels[$role] $x $y 178
    if ($role -eq 'color') {
        $colorButton=Action $query '选择毛色 ▾' $x ($y+24) 178
    } else {
        $box=InputBox $query $x ($y+24) 178 53 $true
        $box.Lines=[string[]]$searches[$role]
        $searchBoxes[$role]=$box
        $hint=Label $query '每行一个日文关键词' ($x+5) ($y+29) 150 19
        $hint.BackColor=[Drawing.Color]::White
        $hint.ForeColor=$muted
        $hint.BringToFront()
        $title=$fieldTitles[$role]
        $baseLabel=$searchLabels[$role]
        $update={
            $count=@(Clean-Names $box.Lines).Count
            $title.Text="$baseLabel · $count"
            $hint.Visible=(!$box.Text -and !$box.Focused)
        }.GetNewClosure()
        $box.Add_TextChanged($update)
        $box.Add_Enter($update)
        $box.Add_Leave($update)
        $hint.Add_Click({ $box.Focus() | Out-Null }.GetNewClosure())
        & $update
    }
    $i++
}

function Get-SelectedColors {
    foreach ($item in $colorMenu.Items) { if ($item.Checked) { $item.Text } }
}
function Update-Colors {
    $selected=@(Get-SelectedColors)
    $fieldTitles['color'].Text="毛色 · $($selected.Count)"
    $colorButton.Text=if ($selected.Count) { '更改毛色 ▾' } else { '选择毛色 ▾' }
    $tips.SetToolTip($colorButton,($selected -join '、'))
}
foreach ($color in @($coatColors+$searches['color'] | Select-Object -Unique)) {
    $item=[Windows.Forms.ToolStripMenuItem]::new($color)
    $item.CheckOnClick=$true
    $item.Checked=$color -cin $searches['color']
    $item.Add_CheckedChanged({ Update-Colors })
    [void]$colorMenu.Items.Add($item)
}
$colorMenu.Add_Closing({ param($sender,$eventArgs) if ($eventArgs.CloseReason -eq 'ItemClicked') { $eventArgs.Cancel=$true } })
$colorButton.Add_Click({ $colorMenu.Show($colorButton,[Drawing.Point]::new(0,$colorButton.Height)) })
Update-Colors

$advanced=Action $form '▸ 高级：牝系始祖' 16 251 192
$advanced.FlatStyle='Flat'
$lineagePanel=Place ([Windows.Forms.Panel]::new()) $form 16 286 788 110
$lineagePanel.Visible=$false
$null=Label $lineagePanel '每行填一个始祖日文名或 netkeiba 档案链接。牝系单独命中也会收录。' 8 0 760
$lineageBox=InputBox $lineagePanel 8 24 534 80 $true
$lineageBox.Lines=[string[]]@($settings.LineageRoots | Where-Object { $_ })
$validation=InputBox $lineagePanel 554 24 226 80 $true
$validation.ReadOnly=$true
$validation.Text='粘贴档案链接后自动核对马名。'
$script:expanded=$false

$output=Section '② 输出与定时' 16 289 788 158
$null=Label $output 'CSV 文件夹' 16 31 102
$folderBox=InputBox $output 118 28 518 27
$folderBox.Text=$settings.Folder
$tips.SetToolTip($folderBox,$folderBox.Text)
$folderBox.Add_TextChanged({ $tips.SetToolTip($folderBox,$folderBox.Text) })
$browse=Action $output '选择文件夹…' 645 25 126
$scheduleSwitch=Place ([Windows.Forms.CheckBox]::new()) $output 16 67 134 27
$scheduleSwitch.Text='启用每周定时'
$day=Place ([Windows.Forms.ComboBox]::new()) $output 158 66 108 27
$day.DropDownStyle='DropDownList'
$day.Items.AddRange([object[]]$dayNames)
$day.SelectedIndex=$settings.Day
$timeBox=InputBox $output 276 67 64 26
$timeBox.Text=$settings.Time
$scheduleInfo=Label $output '' 16 99 754
$scheduleHint=Label $output '自动运行时电脑需保持开机、联网，当前 Windows 账号需保持登录。' 16 126 754
$scheduleHint.ForeColor=$muted

$operations=Section '③ 运行' 16 455 788 113
$operations.Anchor='Bottom, Left, Right'
$status=Label $operations '' 16 23 570 27
$status.AutoEllipsis=$true
$open=Action $operations '打开 CSV 文件夹' 16 72 132
$save=Action $operations '保存设置' 157 72 95
$dirty=Label $operations '' 260 76 84
$dirty.ForeColor=[Drawing.Color]::FromArgb(120,75,13)
$refreshBox=Place ([Windows.Forms.CheckBox]::new()) $operations 347 72 228 31
$refreshBox.Text='本次重新下载出马表'
$run=Action $operations '立即获取' 586 57 186 46
$run.FlatStyle='Flat'
$run.FlatAppearance.BorderSize=0
$run.BackColor=[Drawing.Color]::FromArgb(32,89,180)
$run.ForeColor=[Drawing.Color]::White
$run.Font=[Drawing.Font]::new($form.Font.FontFamily,12,[Drawing.FontStyle]::Bold)
$progress=Place ([Windows.Forms.ProgressBar]::new()) $operations 16 54 548 10
$progress.Style='Marquee'
$progress.Visible=$false
$progress.MarqueeAnimationSpeed=0

function Show-Status([string]$message) {
    $status.Text=$message
    $tips.SetToolTip($status,$message)
}
function Mark-Dirty { $dirty.Text='● 未保存' }
foreach ($box in $searchBoxes.Values) { $box.Add_TextChanged({ Mark-Dirty }) }
$lineageBox.Add_TextChanged({ Mark-Dirty; Update-AdvancedTitle })
$folderBox.Add_TextChanged({ Mark-Dirty })
$day.Add_SelectedIndexChanged({ Mark-Dirty })
$timeBox.Add_TextChanged({ Mark-Dirty })
foreach ($item in $colorMenu.Items) { $item.Add_CheckedChanged({ Mark-Dirty }) }
$restoreDefaults.Add_Click({
    $defaults=Get-SearchSettings (New-DefaultSettings)
    foreach ($role in $searchBoxes.Keys) { $searchBoxes[$role].Lines=[string[]]$defaults[$role] }
    foreach ($item in $colorMenu.Items) { $item.Checked=$false }
    $lineageBox.Clear()
    Mark-Dirty
})

function Save-Settings {
    if ($timeBox.Text -notmatch '^([01]\d|2[0-3]):[0-5]\d$') { throw '请输入 HH:mm 格式，例如 19:00。' }
    if (![IO.Path]::IsPathRooted($folderBox.Text.Trim())) { throw '请填写 CSV 文件夹的完整路径。' }
    $searches=[ordered]@{}
    foreach ($role in $searchLabels.Keys) {
        $searches[$role]=if ($role -eq 'color') { ,@(Get-SelectedColors) } else { ,@(Clean-Names $searchBoxes[$role].Lines) }
    }
    $lineages=@(Clean-Names $lineageBox.Lines)
    if (!$lineages.Count -and !(@($searches.Values | Where-Object { $_ }).Count)) { throw '请至少填写一项查询条件。' }
    $prefs=[ordered]@{
        Searches=$searches
        LineageRoots=$lineages
        Folder=[IO.Path]::GetFullPath($folderBox.Text.Trim())
        Day=$day.SelectedIndex
        Time=$timeBox.Text
    }
    $prefs | ConvertTo-Json | Set-Content -LiteralPath $configPath -Encoding UTF8
    $dirty.Text=''
    return $prefs
}

$psExe=Join-Path $PSHOME 'powershell.exe'
$launcherArgs='-NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -File "'+$launcherPath+'"'
$fetchArgs=$launcherArgs+' -Fetch'
$script:syncSchedule=$false

function Show-Schedule {
    $task=Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
    $enabled=$task -and $task.State -ne 'Disabled'
    $script:syncSchedule=$true
    try { $scheduleSwitch.Checked=[bool]$enabled } finally { $script:syncSchedule=$false }
    if (!$enabled) { $scheduleInfo.Text='定时：未启用'; return }
    $next=(Get-ScheduledTaskInfo -InputObject $task).NextRunTime
    if ($next.Year -le 2000) { $scheduleInfo.Text='定时：已启用 · 下次运行时间暂未提供'; return }
    $dayText=$dayNames[[int]$next.DayOfWeek].Replace('星期','周')
    $scheduleInfo.Text="定时：已启用 · 每$dayText $($next.ToString('HH:mm')) · 下次运行 $($next.ToString('M月d日'))（$dayText）$($next.ToString('HH:mm'))"
}
function Register-WeeklyTask($prefs) {
    $user=[Security.Principal.WindowsIdentity]::GetCurrent().Name
    $action=New-ScheduledTaskAction -Execute $psExe -Argument $fetchArgs
    $at=[datetime]::Today.Add([TimeSpan]::Parse($prefs.Time))
    $trigger=New-ScheduledTaskTrigger -Weekly -DaysOfWeek ([DayOfWeek]$prefs.Day) -At $at
    $principal=New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
    $options=New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 20)
    $null=Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Principal $principal -Settings $options -Force
}

function Update-AdvancedTitle {
    $arrow=if ($script:expanded) { '▾' } else { '▸' }
    $count=@(Clean-Names $lineageBox.Lines).Count
    $advanced.Text="$arrow 高级：牝系始祖 · $count"
}
Update-AdvancedTitle
$advanced.Add_Click({
    $script:expanded=!$script:expanded
    $lineagePanel.Visible=$script:expanded
    $extra=if ($script:expanded) { 116 } else { 0 }
    $form.ClientSize=[Drawing.Size]::new(820,(580+$extra))
    $output.Top=289+$extra
    Update-AdvancedTitle
    if ($script:expanded) { $validationTimer.Start() }
})
$browse.Add_Click({
    $dialog=[Windows.Forms.FolderBrowserDialog]::new()
    try { if ($dialog.ShowDialog($form) -eq 'OK') { $folderBox.Text=$dialog.SelectedPath } }
    finally { $dialog.Dispose() }
})
$open.Add_Click({
    try {
        $folder=[IO.Directory]::CreateDirectory($folderBox.Text.Trim()).FullName
        Start-Process -FilePath explorer.exe -ArgumentList ('"'+$folder+'"')
    } catch { Show-Status $_.Exception.Message }
})
$save.Add_Click({
    try {
        $prefs=Save-Settings
        if ($scheduleSwitch.Checked) { Register-WeeklyTask $prefs; Show-Schedule }
        Show-Status '设置已保存。'
    } catch { Show-Status $_.Exception.Message }
})
$scheduleSwitch.Add_CheckedChanged({
    if ($script:syncSchedule) { return }
    try {
        if ($scheduleSwitch.Checked) { Register-WeeklyTask (Save-Settings) }
        elseif (Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue) {
            Unregister-ScheduledTask -TaskName $taskName -Confirm:$false
        }
    } catch { Show-Status $_.Exception.Message }
    Show-Schedule
})

$script:worker=$null
$timer=[Windows.Forms.Timer]::new()
$timer.Interval=350
$timer.Add_Tick({
    if (!$script:worker.HasExited) {
        if ((Test-Path -LiteralPath $script:stageFile) -and !(Test-Path -LiteralPath $script:cancelFile)) {
            try { Show-Status ([IO.File]::ReadAllText($script:stageFile)) } catch {}
        }
        return
    }
    $timer.Stop()
    $exitCode=$script:worker.ExitCode
    $script:worker.Dispose()
    $script:worker=$null
    $run.Text='立即获取'
    $run.Enabled=$true
    $progress.Visible=$false
    $progress.MarqueeAnimationSpeed=0
    [IO.File]::Delete($script:cancelFile)
    [IO.File]::Delete($script:stageFile)
    $log=Get-Item -LiteralPath $logPath -ErrorAction SilentlyContinue
    if ($log -and $log.LastWriteTimeUtc -ge $script:workerStartedAt) {
        $report=Get-Content -Raw -Encoding UTF8 -LiteralPath $logPath
        Show-Status (($report -split '\r?\n')[0])
        $tips.SetToolTip($status,$report.Trim())
    } else { Show-Status "本次运行未生成日志（进程退出码 $exitCode）。" }
})
$run.Add_Click({
    try {
        if ($script:worker) {
            [IO.File]::WriteAllText($script:cancelFile,'cancel')
            $run.Text='正在取消…'
            $run.Enabled=$false
            Show-Status '等待当前网络请求结束…'
            return
        }
        $null=Save-Settings
        $tempBase=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
        $script:stageFile=$tempBase+'.progress'
        $script:cancelFile=$tempBase+'.cancel'
        $argsForWorker=$fetchArgs+' -ProgressPath "'+$script:stageFile+'" -CancelPath "'+$script:cancelFile+'"'
        if ($refreshBox.Checked) { $argsForWorker+=' -RefreshRaceCache' }
        $script:workerStartedAt=[datetime]::UtcNow
        $script:worker=Start-Process -FilePath $psExe -ArgumentList $argsForWorker -WindowStyle Hidden -PassThru
        $run.Text='取消'
        $progress.Visible=$true
        $progress.MarqueeAnimationSpeed=30
        Show-Status '正在启动查询…'
        $timer.Start()
    } catch { Show-Status $_.Exception.Message }
})

$script:validationWorker=$null
$script:validatedText=$null
$validationTimer=[Windows.Forms.Timer]::new()
$validationTimer.Interval=650
$lineageBox.Add_TextChanged({ $validationTimer.Stop(); $validationTimer.Start() })
$validationTimer.Add_Tick({
    if ($script:validationWorker) {
        if (!$script:validationWorker.HasExited) { return }
        $script:validationWorker.Dispose()
        $script:validationWorker=$null
        $resultPath=$script:validationPath+'.json'
        if ($script:validatedText -ceq $lineageBox.Text) {
            try {
                $results=Get-Content -LiteralPath $resultPath -Raw -Encoding UTF8 | ConvertFrom-Json
                $validation.Lines=[string[]]@($results | ForEach-Object {
                    if ($_.Error) { "未确认：$($_.Error)" } else { "已确认：$($_.Name)（$($_.Id)）" }
                })
            } catch { $validation.Text='本次链接核对未返回结果。' }
        }
        [IO.File]::Delete($script:validationPath)
        [IO.File]::Delete($resultPath)
    }
    if (!$script:expanded -or $script:validatedText -ceq $lineageBox.Text) { $validationTimer.Stop(); return }
    $script:validatedText=$lineageBox.Text
    $links=@(Clean-Names $lineageBox.Lines | Where-Object { $_ -match 'https?://|db\.netkeiba\.com' })
    if (!$links.Count) {
        $validation.Text='粘贴档案链接后自动核对马名。'
        $validationTimer.Stop()
        return
    }
    $valid=@($links | Where-Object { $_ -match '^https://db\.netkeiba\.com/horse/[0-9a-z]{10}/?$' })
    if ($valid.Count -ne $links.Count) {
        $validation.Text='请使用 netkeiba 的 HTTPS 马匹档案链接。'
        $validationTimer.Stop()
        return
    }
    try {
        $script:validationPath=[IO.Path]::GetTempFileName()
        $valid | Set-Content -LiteralPath $script:validationPath -Encoding UTF8
        $validation.Text='正在核对 netkeiba 档案…'
        $script:validationWorker=Start-Process -FilePath $psExe -ArgumentList ($launcherArgs+' -ValidateInput "'+$script:validationPath+'"') -WindowStyle Hidden -PassThru
    } catch {
        $validation.Text=$_.Exception.Message
        $validationTimer.Stop()
    }
})
Show-Schedule
if (Test-Path -LiteralPath $logPath) {
    $report=Get-Content -Raw -Encoding UTF8 -LiteralPath $logPath
    Show-Status (($report -split '\r?\n')[0])
    $tips.SetToolTip($status,$report.Trim())
}
[void]$form.ShowDialog()
$validationTimer.Dispose()
$timer.Dispose()
$colorMenu.Dispose()
$tips.Dispose()

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class JraDpi
{
    [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr context);
    [DllImport("user32.dll")] public static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
}
'@
try {
    if (![JraDpi]::SetProcessDpiAwarenessContext([IntPtr](-4))) {
        [void][JraDpi]::SetThreadDpiAwarenessContext([IntPtr](-4))
    }
}
catch { [void][JraDpi]::SetProcessDPIAware() }
[Windows.Forms.Application]::EnableVisualStyles()
$settings = Read-Settings
$form = [Windows.Forms.Form]::new()
$form.Text = '日本赛马每周出马表'
$form.StartPosition = 'CenterScreen'
$form.ClientSize = [Drawing.Size]::new(852,727)
$form.FormBorderStyle = 'Sizable'
$form.MaximizeBox = $true
$form.AutoScaleDimensions = [Drawing.SizeF]::new(96,96)
$form.AutoScaleMode = 'Dpi'
$form.Font = [Drawing.Font]::new('Times New Roman',10.5)
$ink = [Drawing.Color]::Black
$white = [Drawing.Color]::White
$muted = [Drawing.Color]::FromArgb(64,64,64)
$red = [Drawing.ColorTranslator]::FromHtml('#e91d2a')
$yellow = [Drawing.ColorTranslator]::FromHtml('#fcc20f')
$purple = [Drawing.ColorTranslator]::FromHtml('#6a26a4')
$labelFont = [Drawing.Font]::new('Microsoft YaHei UI',9,[Drawing.FontStyle]::Bold)
$uiBodyFont = [Drawing.Font]::new('Microsoft YaHei UI',9.5)
$sectionFont = [Drawing.Font]::new('Microsoft YaHei UI',13,[Drawing.FontStyle]::Bold)
$form.BackColor = $ink
$form.ForeColor = $ink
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
    $button.Font=$labelFont
    $button.FlatStyle='Flat'
    $button.FlatAppearance.BorderColor=$ink
    $button.FlatAppearance.MouseOverBackColor=$white
    $button.BackColor=$white
    $button.ForeColor=$ink
    return $button
}
function InputBox($parent,$x,$y,$width,$height,[bool]$multiline=$false) {
    $box=[Windows.Forms.TextBox]::new()
    $box.BackColor=$white
    $box.ForeColor=$ink
    $box.BorderStyle='FixedSingle'
    if ($multiline) {
        $box.Multiline=$true
        $box.ScrollBars='Vertical'
    }
    return Place $box $parent $x $y $width $height
}
function Section($parent,$text,$x,$y,$width,$height,$tint) {
    $panel=Place ([Windows.Forms.Panel]::new()) $parent $x $y $width $height
    $panel.BackColor=$tint
    $panel.BorderStyle='FixedSingle'
    $heading=Label $panel $text 0 0 ($width-2) 29
    $heading.BackColor=$white
    $heading.Font=$sectionFont
    $heading.TextAlign='MiddleLeft'
    $heading.Padding=[Windows.Forms.Padding]::new(10,0,0,0)
    $line=Place ([Windows.Forms.Panel]::new()) $panel 0 29 ($width-2) 1
    $line.BackColor=$ink
    return $panel
}

function New-HelpDialog {
    $dialog=[Windows.Forms.Form]::new()
    $dialog.Text='日本赛马每周出马表 · 使用说明'
    $dialog.Font=$uiBodyFont
    $dialog.StartPosition='CenterParent'
    $dialog.FormBorderStyle='FixedDialog'
    $dialog.AutoScaleDimensions=[Drawing.SizeF]::new(96,96)
    $dialog.AutoScaleMode='Dpi'
    $dialog.MinimizeBox=$false
    $dialog.MaximizeBox=$false
    $dialog.ShowInTaskbar=$false
    $dialog.ClientSize=[Drawing.Size]::new(566,395)
    $dialog.BackColor=$ink
    $sheet=Place ([Windows.Forms.Panel]::new()) $dialog 8 8 550 379
    $sheet.BackColor=$white
    $heading=Label $sheet '使用说明' 0 0 550 42
    $heading.BackColor=$ink
    $heading.ForeColor=$white
    $heading.Font=$sectionFont
    $heading.TextAlign='MiddleLeft'
    $heading.Padding=[Windows.Forms.Padding]::new(14,0,0,0)
    $guide=InputBox $sheet 14 53 522 268 $true
    $guide.Font=$uiBodyFont
    $guide.ReadOnly=$true
    $helpText=@'
查询条件
每栏每行填写一个日文查询词。只要任一有效条件命中，就会收录。父名和母父名按完整名称匹配。
在左栏输入名称并保存查询方案，之后可从下拉列表切换名单和牝系条件。
点击左上角 JRA／NAR 字样切换中央赛马与地方赛马。NAR 提供出马表、结果表和母名查询。

牝系始祖
展开左栏的「牝系始祖」，填写日文马名或 netkeiba 马匹档案链接。粘贴链接后可查看核对结果。

输出和定时
先选择「出马表」「结果表」或「特别登录表」，再选择 CSV 文件夹。每种表保存在对应的子文件夹，缓存 10 分钟，勾选重新下载可立即刷新。特别登录表没有骑师信息。
开启每周定时前请选好星期和时间。修改时间后点击「保存设置」。自动运行时，电脑须开机联网，当前 Windows 账号须保持登录。

运行与结果
「立即获取」使用当前条件，仅用于本次运行。要供下次启动或定时使用，请点击「保存设置」。关闭定时会保留任务，下次可以再启用。
查询期间可点击「取消」。每次 CSV 按输出时间另存。预览可按已公布的开赛时间排序，缺失时间排在最后。点左栏「打开运行日志」可查看每次运行的记录。
'@
    $guide.Text=$helpText -replace '\r?\n',[Environment]::NewLine
    $close=Action $sheet '关闭' 412 334 124 32
    $close.DialogResult='Cancel'
    $dialog.CancelButton=$close
    $dialog.ActiveControl=$close
    return $dialog
}

$paper=Place ([Windows.Forms.Panel]::new()) $form 8 8 836 606
$paper.BackColor=$white
$banner=Place ([Windows.Forms.Panel]::new()) $paper 0 0 836 58
$banner.BackColor=$ink
$script:circuit=Get-SelectedCircuit $settings
$brand=Action $banner $script:circuit 12 4 110 50
$brand.Font=[Drawing.Font]::new('Arial Black',27)
$brand.ForeColor=$white
$brand.BackColor=$ink
$brand.FlatAppearance.BorderSize=0
$brand.FlatAppearance.MouseOverBackColor=$purple
$brand.Cursor=[Windows.Forms.Cursors]::Hand
$brand.AccessibleName='切换 JRA 和 NAR'
$tips.SetToolTip($brand,'点击切换 JRA 中央赛马／NAR 地方赛马。')
$product=Label $banner '每周出马表' 124 7 475 44
$product.Font=[Drawing.Font]::new('Microsoft YaHei UI',19,[Drawing.FontStyle]::Bold)
$product.ForeColor=$white
$product.TextAlign='MiddleLeft'
$helpStripe=Place ([Windows.Forms.Panel]::new()) $banner 674 14 145 32
$helpStripe.BackColor=$purple
$help=Action $helpStripe '使用说明' 5 0 140 30
$help.BackColor=$yellow
$help.FlatAppearance.MouseOverBackColor=$yellow
$help.Add_Click({
    $dialog=New-HelpDialog
    try {
        if ($script:circuit -eq 'NAR') { Set-WindowPalette @(Get-WindowPalette $dialog) $true }
        [void]$dialog.ShowDialog($form)
    } finally { $dialog.Dispose() }
})

$workspace=Place ([Windows.Forms.Panel]::new()) $paper 0 58 836 424
$workspace.BackColor=$white
$workspace.AutoScroll=$true
$catalog=Place ([Windows.Forms.Panel]::new()) $workspace 0 0 832 510
$left=Section $catalog '查询规则与方案' 16 12 177 310 ([Drawing.ColorTranslator]::FromHtml('#b3bd95'))
$rule=Label $left "每行一个日文关键词`r`n同栏与跨栏均取「或」`r`n任一条件命中就收录`r`n空栏不参与" 12 43 151 77
$rule.Font=$uiBodyFont
$restoreDefaults=Action $left '恢复默认名单' 12 128 151 31
$openLogs=Action $left '打开运行日志' 12 169 151 30
$openLogs.ForeColor=[Drawing.ColorTranslator]::FromHtml('#0000ee')
$openLogs.Add_Click({
    $path=[IO.Directory]::CreateDirectory($logFolder).FullName
    Start-Process -FilePath explorer.exe -ArgumentList ('"'+$path+'"')
})
$null=Label $left '选择或输入方案名称' 12 211 152
$presetBox=Place ([Windows.Forms.ComboBox]::new()) $left 12 237 151 27
$presetBox.DropDownStyle='DropDown'
$presetSave=Action $left '保存查询方案' 12 268 151 30
$query=Section $catalog '查询条件' 207 12 607 239 ([Drawing.ColorTranslator]::FromHtml('#8e8a25'))
$cardTints='#b3bd95','#d77a7a','#8c9ae0','#9ab6c8','#e6915d','#c0d4a7','#a5b8c0','#8e8a25'
$searchBoxes=@{}
$fieldTitles=@{}
$searches=Get-SearchSettings $settings
$colorMenu=[Windows.Forms.ContextMenuStrip]::new()
$i=0
foreach ($role in ($searchLabels.Keys | Where-Object { $_ -ne 'mother_name' })) {
    $x=10+148*($i%4)
    $y=40+96*[Math]::Floor($i/4)
    $card=Place ([Windows.Forms.Panel]::new()) $query $x $y 141 88
    $card.BackColor=[Drawing.ColorTranslator]::FromHtml($cardTints[$i])
    $card.BorderStyle='FixedSingle'
    $fieldTitles[$role]=Label $card $searchLabels[$role] 0 0 139 23
    $fieldTitles[$role].Font=$labelFont
    $fieldTitles[$role].BackColor=$white
    $fieldTitles[$role].Padding=[Windows.Forms.Padding]::new(6,3,0,0)
    $divider=Place ([Windows.Forms.Panel]::new()) $card 0 23 139 1
    $divider.BackColor=$ink
    if ($role -eq 'color') {
        $colorButton=Action $card '选择毛色 ▾' 7 40 125
        $fieldTitles['mother_name']=Label $card '' 0 0 139 23
        $fieldTitles['mother_name'].Font=$labelFont
        $fieldTitles['mother_name'].BackColor=$white
        $fieldTitles['mother_name'].Padding=[Windows.Forms.Padding]::new(6,3,0,0)
        $motherBox=InputBox $card 7 31 125 48 $true
        $motherBox.WordWrap=$false
        $motherBox.Lines=[string[]]$searches['mother_name']
        $searchBoxes['mother_name']=$motherBox
        $tips.SetToolTip($motherBox,'NAR 母名，每行填写一个日文查询词。')
        $motherBox.Add_TextChanged({ Update-MotherTitle })
    } else {
        $box=InputBox $card 7 31 125 48 $true
        $box.WordWrap=$false
        $box.Lines=[string[]]$searches[$role]
        $searchBoxes[$role]=$box
        $tips.SetToolTip($box,'每行输入一个日文关键词。留空时此项不参与查询。')
        $title=$fieldTitles[$role]
        $baseLabel=$searchLabels[$role]
        $update={
            $count=@(Clean-Names $box.Lines).Count
            $title.Text="$baseLabel · $count"
        }.GetNewClosure()
        $box.Add_TextChanged($update)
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
function Add-ColorOption([string]$color, [bool]$checked) {
    $item=[Windows.Forms.ToolStripMenuItem]::new($color)
    $item.CheckOnClick=$true
    $item.Checked=$checked
    $item.Add_CheckedChanged({ Update-Colors; Mark-Dirty })
    [void]$colorMenu.Items.Add($item)
}
foreach ($color in @($coatColors+$searches['color'] | Select-Object -Unique)) {
    Add-ColorOption $color ($color -cin $searches['color'])
}
$colorMenu.Add_Closing({ param($sender,$eventArgs) if ($eventArgs.CloseReason -eq 'ItemClicked') { $eventArgs.Cancel=$true } })
$colorButton.Add_Click({ $colorMenu.Show($colorButton,[Drawing.Point]::new(0,$colorButton.Height)) })
Update-Colors

$lineagePanel=Place ([Windows.Forms.Panel]::new()) $catalog 207 262 607 32
$lineagePanel.BorderStyle='FixedSingle'
$lineagePanel.BackColor=$white
$advanced=Action $lineagePanel '▸ 牝系始祖' 0 0 605 30
$advanced.FlatAppearance.BorderSize=0
$advanced.Font=$sectionFont
$advanced.TextAlign='MiddleLeft'
$advanced.Padding=[Windows.Forms.Padding]::new(9,0,0,0)
$lineageContent=Place ([Windows.Forms.Panel]::new()) $lineagePanel 0 31 605 92
$lineageContent.BackColor=[Drawing.ColorTranslator]::FromHtml('#8c9ae0')
$lineageContent.BorderStyle='FixedSingle'
$lineageContent.Visible=$false
$lineageHint=Label $lineageContent '每行填写一个日文马名或 netkeiba 档案链接。' 11 5 581 25
$lineageHint.Font=$uiBodyFont
$lineageHint.TextAlign='MiddleLeft'
$lineageBox=InputBox $lineageContent 11 37 342 45 $true
$lineageBox.Font=$uiBodyFont
$lineageBox.Lines=[string[]]@($settings.LineageRoots | Where-Object { $_ })
$validation=InputBox $lineageContent 364 37 228 45 $true
$validation.Font=$uiBodyFont
$validation.ReadOnly=$true
$validation.Text='粘贴档案链接后自动核对马名。'
$script:expanded=$false

$output=Section $catalog '输出与定时' 207 304 607 183 ([Drawing.ColorTranslator]::FromHtml('#9ab6c8'))
$modeTitle=Label $output '输出类型' 12 41 93
$modeTitle.Font=$labelFont
$modeButtons=@{}
$modeX=106
foreach ($mode in $reportModes.Keys) {
    $option=Place ([Windows.Forms.RadioButton]::new()) $output $modeX 36 119 30
    $option.Text=$reportModes[$mode].Label
    $option.Font=$labelFont
    $option.Appearance='Button'
    $option.TextAlign='MiddleCenter'
    $option.FlatStyle='Flat'
    $option.FlatAppearance.BorderSize=1
    $option.FlatAppearance.BorderColor=$ink
    $option.FlatAppearance.CheckedBackColor=$yellow
    $option.ForeColor=$ink
    $modeButtons[$mode]=$option
    $modeX+=126
}
$modeButtons[(Get-SelectedMode $settings)].Checked=$true
$null=Label $output 'CSV 文件夹' 12 78 93
$folderBox=InputBox $output 106 75 377 27
$folderBox.Text=$settings.Folder
$tips.SetToolTip($folderBox,$folderBox.Text)
$folderBox.Add_TextChanged({ $tips.SetToolTip($folderBox,$folderBox.Text) })
$browse=Action $output '选择文件夹…' 491 72 103
$scheduleSwitch=Place ([Windows.Forms.CheckBox]::new()) $output 12 107 134 27
$scheduleSwitch.Text='启用每周定时'
$day=Place ([Windows.Forms.ComboBox]::new()) $output 158 107 108 27
$day.DropDownStyle='DropDownList'
$day.DrawMode='OwnerDrawFixed'
$day.Add_DrawItem({
    param($sender,$item)
    if ($item.Index -lt 0) { return }
    $selected=($item.State -band [Windows.Forms.DrawItemState]::Selected) -ne 0
    if ($selected -and ($item.State -band [Windows.Forms.DrawItemState]::ComboBoxEdit) -eq 0) {
        $back=[System.Drawing.SystemColors]::Highlight
        $fore=[System.Drawing.SystemColors]::HighlightText
    } else {
        $back=$sender.BackColor
        $fore=$sender.ForeColor
    }
    $brush=[Drawing.SolidBrush]::new($back)
    try { $item.Graphics.FillRectangle($brush,$item.Bounds) } finally { $brush.Dispose() }
    $flags=[Windows.Forms.TextFormatFlags]'Left, VerticalCenter, SingleLine, NoPrefix'
    [Windows.Forms.TextRenderer]::DrawText($item.Graphics,[string]$sender.Items[$item.Index],$item.Font,$item.Bounds,$fore,$flags)
    $item.DrawFocusRectangle()
})
$day.Items.AddRange([object[]]$dayNames)
$day.SelectedIndex=$settings.Day
$timeBox=InputBox $output 276 108 64 26
$timeBox.Text=$settings.Time
$scheduleInfo=Label $output '' 12 136 580 20
$scheduleHint=Label $output '请保持电脑开机、联网，并保持 Windows 登录。' 12 154 580 25
$scheduleHint.Font=$uiBodyFont
$scheduleHint.TextAlign='MiddleLeft'
$scheduleHint.ForeColor=$muted

$footer=Place ([Windows.Forms.Panel]::new()) $paper 0 490 836 138
$footer.BackColor=$white
$footer.AutoScroll=$true
$operations=Section $footer '运行' 16 0 798 135 $white
$status=InputBox $operations 10 35 564 51 $true
$status.Font=$uiBodyFont
$status.ReadOnly=$true
$status.BorderStyle='None'
$status.BackColor=$white
$open=Action $operations '打开 CSV 文件夹' 10 96 150 32
$open.ForeColor=[Drawing.ColorTranslator]::FromHtml('#0000ee')
$open.Font=[Drawing.Font]::new('Microsoft YaHei UI',9,[Drawing.FontStyle]::Underline)
$save=Action $operations '保存设置' 170 96 91 32
$dirty=Label $operations '' 272 104 80
$refreshBox=Place ([Windows.Forms.CheckBox]::new()) $operations 355 97 218 30
$refreshBox.Text='本次重新下载出马表'
$cta=Place ([Windows.Forms.Panel]::new()) $operations 587 65 198 61
$cta.BackColor=$red
$cta.BorderStyle='FixedSingle'
$run=Action $cta '立即获取' 10 8 176 43
$run.BackColor=$ink
$run.FlatAppearance.MouseOverBackColor=$ink
$run.ForeColor=$white
$run.Font=[Drawing.Font]::new('Microsoft YaHei UI',12,[Drawing.FontStyle]::Bold)
$progress=Place ([Windows.Forms.ProgressBar]::new()) $operations 10 87 555 7
$progress.Style='Marquee'
$progress.Visible=$false
$progress.MarqueeAnimationSpeed=0

function Show-Status([string]$message) {
    $status.Text=$message -replace '\r?\n',[Environment]::NewLine
    $status.Select(0,0)
    $tips.SetToolTip($status,$message)
}
function Mark-Dirty { $dirty.Text='● 未保存' }
function Update-MotherTitle {
    $fieldTitles['mother_name'].Text="母名 · $(@(Clean-Names $motherBox.Lines).Count)"
}
function Get-WindowMode {
    foreach ($mode in $reportModes.Keys) { if ($modeButtons[$mode].Checked) { return $mode } }
}
function Update-WindowMode {
    $nar=$script:circuit -eq 'NAR'
    $brand.Text=$script:circuit
    $form.Text="日本赛马每周出马表 · $($script:circuit)"
    $product.Text=if ($nar) { '地方赛马' } else { '每周出马表' }
    $modeButtons['g'].Enabled=!$nar
    $modeButtons['g'].Visible=!$nar
    if ($nar -and $modeButtons['g'].Checked) { $modeButtons['deba'].Checked=$true }
    $colorButton.Visible=!$nar
    $fieldTitles['color'].Visible=!$nar
    $motherBox.Visible=$nar
    $fieldTitles['mother_name'].Visible=$nar
    Update-MotherTitle
    foreach ($button in $modeButtons.Values) {
        $fill=if ($button.Checked) { $yellow } else { $white }
        $button.BackColor=Convert-AppColor $fill $nar
        $button.FlatAppearance.MouseOverBackColor=$button.BackColor
        $button.FlatAppearance.CheckedBackColor=Convert-AppColor $yellow $nar
    }
    $mode=Get-WindowMode
    if (!$mode) { return }
    $refreshBox.Text="重新下载$($reportModes[$mode].Label)"
    $searchBoxes['jockey_name'].Enabled=$mode -ne 'g'
    $fieldTitles['jockey_name'].Text=if ($mode -eq 'g') { '骑师 · 尚未公布' }
        else { "骑师 · $(@(Clean-Names $searchBoxes['jockey_name'].Lines).Count)" }
}
$windowPalette=@(Get-WindowPalette $form)
$brand.Add_Click({
    $script:circuit=if ($script:circuit -eq 'NAR') { 'JRA' } else { 'NAR' }
    Set-WindowPalette $windowPalette ($script:circuit -eq 'NAR')
    Update-WindowMode
    Mark-Dirty
    Show-Status "已切换到 $script:circuit。"
})
foreach ($option in $modeButtons.Values) {
    $option.Add_CheckedChanged({ param($sender,$eventArgs) if ($sender.Checked) { Mark-Dirty; Update-WindowMode } })
}
if ($script:circuit -eq 'NAR') { Set-WindowPalette $windowPalette $true }
Update-WindowMode
foreach ($box in $searchBoxes.Values) { $box.Add_TextChanged({ Mark-Dirty }) }
$lineageBox.Add_TextChanged({ Mark-Dirty; Update-AdvancedTitle })
$folderBox.Add_TextChanged({ Mark-Dirty })
$day.Add_SelectedIndexChanged({ Mark-Dirty })
$timeBox.Add_TextChanged({ Mark-Dirty })
$restoreDefaults.Add_Click({
    $defaults=Get-SearchSettings (New-DefaultSettings)
    foreach ($role in $searchBoxes.Keys) { $searchBoxes[$role].Lines=[string[]]$defaults[$role] }
    foreach ($item in $colorMenu.Items) { $item.Checked=$false }
    $lineageBox.Clear()
    Update-WindowMode
    Mark-Dirty
})

function Get-WindowQuery {
    $searches=[ordered]@{}
    foreach ($role in $searchLabels.Keys) {
        $searches[$role]=if ($role -eq 'color') { ,@(Get-SelectedColors) } else { ,@(Clean-Names $searchBoxes[$role].Lines) }
    }
    $lineages=@(Clean-Names $lineageBox.Lines)
    return @{ Searches=$searches; LineageRoots=$lineages }
}
function Get-WindowSettings([switch]$ForManual) {
    if (!$ForManual -and $timeBox.Text -notmatch '^([01]\d|2[0-3]):[0-5]\d$') { throw '请输入 HH:mm 格式，例如 19:00。' }
    if (![IO.Path]::IsPathRooted($folderBox.Text.Trim())) { throw '请填写 CSV 文件夹的完整路径。' }
    $query=Get-WindowQuery
    $mode=Get-WindowMode
    if (!$query.LineageRoots.Count -and !(@(Get-EffectiveSearchRoles $query.Searches $mode $script:circuit).Count)) {
        $hint=if ($script:circuit -eq 'NAR') { 'NAR 不提供毛色查询。' } elseif ($mode -eq 'g') { '特别登录表不支持骑师查询。' } else { '' }
        throw "请至少填写一项当前表型支持的条件。$hint"
    }
    return [ordered]@{
        Searches=$query.Searches
        LineageRoots=$query.LineageRoots
        Folder=[IO.Path]::GetFullPath($folderBox.Text.Trim())
        OutputMode=$mode
        Circuit=$script:circuit
        Day=$day.SelectedIndex
        Time=$timeBox.Text
    }
}

function Refresh-PresetList {
    $presetBox.Items.Clear()
    foreach ($preset in (Read-QueryPresets | Sort-Object Name)) { [void]$presetBox.Items.Add($preset.Name) }
}
try { Refresh-PresetList } catch { Show-Status "无法读取查询方案：$($_.Exception.Message)" }
$presetSave.Add_Click({
    try {
        $name=$presetBox.Text.Trim()
        Save-QueryPreset $name (Get-WindowQuery)
        Refresh-PresetList
        $presetBox.Text=$name
        Show-Status "已保存查询方案「$name」。"
    } catch { Show-Status $_.Exception.Message }
})
$presetBox.Add_SelectionChangeCommitted({
    try {
        $preset=Read-QueryPresets | Where-Object { $_.Name -ceq $presetBox.SelectedItem } | Select-Object -First 1
        if (!$preset) { return }
        $names=Get-SearchSettings $preset
        foreach ($role in $searchBoxes.Keys) { $searchBoxes[$role].Lines=[string[]]$names[$role] }
        foreach ($name in $names['color']) {
            if ($name -cnotin @($colorMenu.Items | ForEach-Object Text)) { Add-ColorOption $name $true }
        }
        foreach ($item in $colorMenu.Items) { $item.Checked=$item.Text -cin $names['color'] }
        $lineageBox.Lines=[string[]]@($preset.LineageRoots)
        Update-WindowMode
        Mark-Dirty
    } catch { Show-Status $_.Exception.Message }
})

$psExe=Join-Path $PSHOME 'powershell.exe'
$launcherArgs='-NoProfile -NonInteractive -ExecutionPolicy RemoteSigned -File "'+$launcherPath+'"'
$fetchArgs=$launcherArgs+' -Fetch'
$script:syncSchedule=$false

function Show-Schedule {
    $task=Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
    $enabled=$task -and $task.State -ne 'Disabled'
    $script:syncSchedule=$true
    try { $scheduleSwitch.Checked=[bool]$enabled } finally { $script:syncSchedule=$false }
    if (!$enabled) {
        $scheduleInfo.Text=if ($task) { '定时：已停用，原计划保留' } else { '定时：未启用' }
        return
    }
    $next=(Get-ScheduledTaskInfo -InputObject $task).NextRunTime
    if ($next.Year -le 2000) { $scheduleInfo.Text='定时：已启用 · 下次运行时间暂未提供'; return }
    $dayText=$dayNames[[int]$next.DayOfWeek].Replace('星期','周')
    $scheduleInfo.Text="定时：已启用 · 每$dayText $($next.ToString('HH:mm')) · 下次运行 $($next.ToString('M月d日'))（$dayText）$($next.ToString('HH:mm'))"
}
function Update-WeeklyTask($prefs, [switch]$Existing) {
    $action=New-ScheduledTaskAction -Execute $psExe -Argument $fetchArgs
    $at=[datetime]::Today.Add([TimeSpan]::Parse($prefs.Time))
    $trigger=New-ScheduledTaskTrigger -Weekly -DaysOfWeek ([DayOfWeek]$prefs.Day) -At $at
    if ($Existing) {
        $null=Set-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger
        return
    }
    $user=[Security.Principal.WindowsIdentity]::GetCurrent().Name
    $principal=New-ScheduledTaskPrincipal -UserId $user -LogonType Interactive -RunLevel Limited
    $options=New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 20)
    $null=Register-ScheduledTask -TaskName $taskName -Action $action -Trigger $trigger -Principal $principal -Settings $options -Force
}

function Update-AdvancedTitle {
    $arrow=if ($script:expanded) { '▾' } else { '▸' }
    $count=@(Clean-Names $lineageBox.Lines).Count
    $advanced.Text="$arrow 牝系始祖 · $count"
}
function Update-CatalogLayout {
    if ($form.WindowState -eq 'Minimized') { return }
    $scale=$form.CurrentAutoScaleDimensions.Width/96
    $frame=[int][Math]::Round(8*$scale)
    $gap=[int][Math]::Round(10*$scale)
    $rail=[int][Math]::Round(832*$scale)
    $lineagePanel.Height=if ($script:expanded) { [int][Math]::Round(125*$scale) } else { [int][Math]::Round(32*$scale) }
    $lineageContent.Visible=$script:expanded
    $paper.SetBounds($frame,$frame,($form.ClientSize.Width-2*$frame),($form.ClientSize.Height-2*$frame))
    $banner.Width=$paper.ClientSize.Width
    $helpStripe.Left=$banner.ClientSize.Width-$helpStripe.Width-2*$frame
    $footer.AutoScrollPosition=[Drawing.Point]::Empty
    $footerHeight=$operations.Height+$gap
    if ($paper.ClientSize.Width -lt $rail) { $footerHeight+=[Windows.Forms.SystemInformation]::HorizontalScrollBarHeight }
    $footer.SetBounds(0,($paper.ClientSize.Height-$footerHeight),$paper.ClientSize.Width,$footerHeight)
    $operations.Left=[Math]::Max($frame,([int](($footer.ClientSize.Width-$operations.Width)/2)))
    $footer.AutoScrollMinSize=[Drawing.Size]::new(($operations.Right+$frame),0)
    $workspace.AutoScrollPosition=[Drawing.Point]::Empty
    $workspace.SetBounds(0,$banner.Bottom,$paper.ClientSize.Width,($footer.Top-$banner.Bottom))
    $output.Top=$lineagePanel.Bottom+$gap
    $catalog.SetBounds([Math]::Max(0,[int](($workspace.ClientSize.Width-$rail)/2)),0,$rail,($output.Bottom+$frame))
    $workspace.AutoScrollMinSize=[Drawing.Size]::new($catalog.Right,$catalog.Height)
}
Update-AdvancedTitle
$form.Add_Load({
    $working=[Windows.Forms.Screen]::FromControl($form).WorkingArea
    $scale=$form.CurrentAutoScaleDimensions.Width/96
    $form.MinimumSize=[Drawing.Size]::new(
        [Math]::Min($working.Width,[int][Math]::Round(640*$scale)),
        [Math]::Min($working.Height,[int][Math]::Round(440*$scale))
    )
    $form.Width=[Math]::Min($working.Width,$form.Width)
    $form.Height=[Math]::Min($working.Height,$form.Height)
    $script:layoutReady=$true
    Update-CatalogLayout
})
$form.Add_Resize({ if ($script:layoutReady) { Update-CatalogLayout } })
if ($form.PSObject.Methods['add_DpiChanged']) {
    $form.Add_DpiChanged({ if ($script:layoutReady) { Update-CatalogLayout } })
}
$advanced.Add_Click({
    $script:expanded=!$script:expanded
    Update-CatalogLayout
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
        $mode=Get-WindowMode
        $path=Get-ReportFolder $folderBox.Text.Trim() $reportModes[$mode].Label $script:circuit
        $folder=[IO.Directory]::CreateDirectory($path).FullName
        Start-Process -FilePath explorer.exe -ArgumentList ('"'+$folder+'"')
    } catch { Show-Status $_.Exception.Message }
})
$save.Add_Click({
    try {
        $prefs=Get-WindowSettings
        $task=Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
        if ($task) { Update-WeeklyTask $prefs -Existing }
        $prefs | ConvertTo-Json | Set-Content -LiteralPath $configPath -Encoding UTF8
        $dirty.Text=''
        Show-Schedule
        Show-Status '设置已保存。'
    } catch { Show-Status $_.Exception.Message }
})
$scheduleSwitch.Add_CheckedChanged({
    if ($script:syncSchedule) { return }
    try {
        $task=Get-ScheduledTask -TaskName $taskName -ErrorAction SilentlyContinue
        if ($scheduleSwitch.Checked) {
            if ($task) { $null=Enable-ScheduledTask -TaskName $taskName }
            else { Update-WeeklyTask (Read-Settings) }
            if ($dirty.Text) { Show-Status '定时任务使用已保存的设置。当前改动尚未保存。' }
        } elseif ($task) {
            $null=Disable-ScheduledTask -TaskName $taskName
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
    [IO.File]::Delete($script:manualSettingsPath)
    if (Test-Path -LiteralPath $script:manualReportPath) {
        Show-Status (Get-Content -Raw -Encoding UTF8 -LiteralPath $script:manualReportPath)
    } else { Show-Status "本次运行未生成日志（进程退出码 $exitCode）。" }
    if (Test-Path -LiteralPath $script:previewResultPath) {
        try {
            $previewResult=Get-Content -Raw -Encoding UTF8 -LiteralPath $script:previewResultPath | ConvertFrom-Json
            if ($exitCode -eq 0) { Show-RacePreview $form $previewResult }
        } catch {
            Show-Status ($status.Text.TrimEnd() + [Environment]::NewLine + "预览无法打开：$($_.Exception.Message)")
        } finally { [IO.File]::Delete($script:previewResultPath) }
    }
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
        $prefs=Get-WindowSettings -ForManual
        $tempBase=Join-Path ([IO.Path]::GetTempPath()) ([guid]::NewGuid().ToString())
        $script:stageFile=$tempBase+'.progress'
        $script:cancelFile=$tempBase+'.cancel'
        $script:manualSettingsPath=$tempBase+'.settings.json'
        $script:previewResultPath=$tempBase+'.result.json'
        $script:manualReportPath=New-RunReportPath
        $prefs | ConvertTo-Json | Set-Content -LiteralPath $script:manualSettingsPath -Encoding UTF8
        $argsForWorker=$fetchArgs+' -ProgressPath "'+$script:stageFile+'" -CancelPath "'+$script:cancelFile+'"'
        $argsForWorker+=' -SettingsInput "'+$script:manualSettingsPath+'" -RunReportPath "'+$script:manualReportPath+'"'
        $argsForWorker+=' -PreviewResultPath "'+$script:previewResultPath+'"'
        if ($refreshBox.Checked) { $argsForWorker+=' -RefreshRaceCache' }
        $script:worker=Start-Process -FilePath $psExe -ArgumentList $argsForWorker -WindowStyle Hidden -PassThru
        $run.Text='取消'
        $progress.Visible=$true
        $progress.MarqueeAnimationSpeed=30
        Show-Status '正在启动查询…'
        $timer.Start()
    } catch {
        if (!$script:worker -and $script:manualSettingsPath) { [IO.File]::Delete($script:manualSettingsPath) }
        Show-Status $_.Exception.Message
    }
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
    Show-Status $report.Trim()
}
[void]$form.ShowDialog()
$validationTimer.Dispose()
$timer.Dispose()
$colorMenu.Dispose()
$tips.Dispose()

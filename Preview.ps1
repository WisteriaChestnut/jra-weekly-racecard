function Get-PreviewMatches($row) {
    $captions=@{
        命中父='父'; 命中母父='母父'; 命中马主='马主'; 命中生产者='生产者'
        命中骑师='骑师'; 命中马名='马名'; 命中练马师='练马师'; 命中毛色='毛色'; 命中牝系始祖='牝系'; 命中母名='母名'
    }
    $matchesForRow=foreach ($name in @($hitColumns.Values)+@('命中牝系始祖')) {
        if ($row.$name) { "$($captions[$name]) $($row.$name)" }
    }
    return $matchesForRow -join ' / '
}

function Add-PreviewMetric($panel, [string]$caption, [string]$value, [string]$color, [int]$column) {
    $tile=[Windows.Forms.Panel]::new()
    $tile.Dock='Fill'
    $tile.Margin=[Windows.Forms.Padding]::new(5,3,5,3)
    $tile.BorderStyle='FixedSingle'
    $tile.BackColor=[Drawing.ColorTranslator]::FromHtml($color)
    $captionLabel=[Windows.Forms.Label]::new()
    $captionLabel.Text=$caption
    $captionLabel.Font=$labelFont
    $captionLabel.BackColor=$white
    $captionLabel.Dock='Top'
    $captionLabel.Height=24
    $captionLabel.TextAlign='MiddleLeft'
    $captionLabel.Padding=[Windows.Forms.Padding]::new(9,0,0,0)
    $figure=[Windows.Forms.Label]::new()
    $figure.Text=$value
    $figure.Dock='Fill'
    $figure.TextAlign='TopLeft'
    $figure.Padding=[Windows.Forms.Padding]::new(9,6,0,0)
    $figure.Font=[Drawing.Font]::new('Microsoft YaHei UI',12,[Drawing.FontStyle]::Bold)
    $figure.AutoEllipsis=$true
    $tile.Controls.Add($figure)
    $tile.Controls.Add($captionLabel)
    $panel.Controls.Add($tile,$column,0)
}

function Set-PreviewRows($table,$rows,$fieldList,$mode) {
    $table.Rows.Clear()
    foreach ($row in $rows) {
        $values=[object[]]@(foreach ($field in $fieldList) {
            switch ($field.Key) {
                '场次' { "$($row.场次)R" }
                'post' {
                    if ($row.日本开赛时间 -and $row.北京开赛时间) {
                        "$($row.日本开赛时间.Substring(11)) / $($row.北京开赛时间.Substring(11))"
                    } else { '—' }
                }
                '头数' { if ($row.出赛头数) { $row.出赛头数 } else { $row.名单头数 } }
                'matches' { Get-PreviewMatches $row }
                default { [string]$row.($field.Key) }
            }
        })
        $index=$table.Rows.Add($values)
        for ($i=0; $i -lt $values.Count; $i++) { $table.Rows[$index].Cells[$i].ToolTipText=[string]$values[$i] }
        if ($mode -eq 'result') {
            $cell=$table.Rows[$index].Cells['名次']
            $medal=Get-PodiumColor ([string]$cell.Value)
            if (!$medal.IsEmpty) {
                $cell.Style.BackColor=$medal
                $cell.Style.SelectionBackColor=$medal
                $cell.Style.ForeColor=[Drawing.Color]::Black
                $cell.Style.SelectionForeColor=[Drawing.Color]::Black
                $cell.Style.Font=$labelFont
            }
        }
    }
    $table.ClearSelection()
}

function New-RacePreview($owner, $result) {
    $rows=@(Import-Csv -LiteralPath $result.CsvPath -Encoding UTF8)
    $label=$reportModes[$result.Mode].Label
    $circuit=Get-SelectedCircuit $result
    $preview=[Windows.Forms.Form]::new()
    $preview.Text="$circuit · ${label}预览"
    $preview.Font=$uiBodyFont
    $preview.AutoScaleDimensions=[Drawing.SizeF]::new(96,96)
    $preview.AutoScaleMode='Dpi'
    $preview.StartPosition='CenterParent'
    $preview.BackColor=$ink
    $preview.Padding=[Windows.Forms.Padding]::new(8)
    $preview.ShowInTaskbar=$false
    $preview.MinimizeBox=$false
    $screen=[Windows.Forms.Screen]::FromControl($owner).WorkingArea
    $preview.Size=[Drawing.Size]::new([Math]::Min(1430,$screen.Width-16),[Math]::Min(660,$screen.Height-16))
    $preview.MinimumSize=[Drawing.Size]::new([Math]::Min(620,$screen.Width-16),[Math]::Min(420,$screen.Height-16))

    $layout=[Windows.Forms.TableLayoutPanel]::new()
    $layout.Dock='Fill'
    $layout.BackColor=$white
    $layout.ColumnCount=1
    $layout.RowCount=4
    [void]$layout.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new('Percent',100))
    [void]$layout.RowStyles.Add([Windows.Forms.RowStyle]::new('Absolute',58))
    [void]$layout.RowStyles.Add([Windows.Forms.RowStyle]::new('Absolute',82))
    [void]$layout.RowStyles.Add([Windows.Forms.RowStyle]::new('Percent',100))
    [void]$layout.RowStyles.Add([Windows.Forms.RowStyle]::new('Absolute',49))
    $preview.Controls.Add($layout)

    $mast=[Windows.Forms.Panel]::new()
    $mast.Dock='Fill'
    $mast.BackColor=$ink
    $mast.Margin=[Windows.Forms.Padding]::new(0)
    $logo=Label $mast $circuit 16 4 94 47
    $logo.Font=[Drawing.Font]::new('Arial Black',24)
    $logo.ForeColor=$white
    $logo.TextAlign='MiddleLeft'
    $title=Label $mast $label 113 6 318 43
    $title.Font=[Drawing.Font]::new('Microsoft YaHei UI',19,[Drawing.FontStyle]::Bold)
    $title.ForeColor=$white
    $title.TextAlign='MiddleLeft'
    if ($result.Partial) {
        $warning=Label $mast '部分结果' 454 15 100 28
        $warning.Font=$labelFont
        $warning.TextAlign='MiddleCenter'
        $warning.BackColor=$yellow
    }
    $layout.Controls.Add($mast,0,0)

    $metrics=[Windows.Forms.TableLayoutPanel]::new()
    $metrics.Dock='Fill'
    $metrics.Padding=[Windows.Forms.Padding]::new(7,4,7,4)
    $metrics.ColumnCount=3
    $metrics.RowCount=1
    foreach ($width in 23,23,54) { [void]$metrics.ColumnStyles.Add([Windows.Forms.ColumnStyle]::new('Percent',$width)) }
    $races=@($rows | ForEach-Object { "$($_.比赛日期)|$($_.赛马场)|$($_.场次)" } | Sort-Object -Unique)
    $dates=@($rows | ForEach-Object { $_.比赛日期 } | Sort-Object -Unique)
    $span=if ($dates.Count -gt 1) { "$($dates[0]) 至 $($dates[-1])" }
        elseif ($dates.Count -eq 1) { $dates[0] } else { '—' }
    Add-PreviewMetric $metrics '匹配记录' "$($rows.Count) 条" '#b3bd95' 0
    Add-PreviewMetric $metrics '涉及赛事' "$($races.Count) 场" '#8c9ae0' 1
    Add-PreviewMetric $metrics '比赛日期' $span '#9ab6c8' 2
    $layout.Controls.Add($metrics,0,1)

    $table=[Windows.Forms.DataGridView]::new()
    $table.Dock='Fill'
    $table.Margin=[Windows.Forms.Padding]::new(12,0,12,0)
    $table.ReadOnly=$true
    $table.BackgroundColor=$white
    $table.BorderStyle='FixedSingle'
    $table.GridColor=[Drawing.ColorTranslator]::FromHtml('#a5b8c0')
    $table.RowHeadersVisible=$false
    $table.AllowUserToAddRows=$false
    $table.AllowUserToDeleteRows=$false
    $table.AllowUserToResizeRows=$false
    $table.AutoSizeColumnsMode='Fill'
    $table.SelectionMode='FullRowSelect'
    $table.MultiSelect=$false
    $table.RowTemplate.Height=29
    $table.EnableHeadersVisualStyles=$false
    $table.ColumnHeadersHeight=32
    $table.ColumnHeadersHeightSizeMode='DisableResizing'
    $table.ColumnHeadersDefaultCellStyle.BackColor=$ink
    $table.ColumnHeadersDefaultCellStyle.ForeColor=$white
    $table.ColumnHeadersDefaultCellStyle.SelectionBackColor=$ink
    $table.ColumnHeadersDefaultCellStyle.Font=$labelFont
    $table.DefaultCellStyle.Padding=[Windows.Forms.Padding]::new(4,0,4,0)
    $table.DefaultCellStyle.SelectionBackColor=[Drawing.ColorTranslator]::FromHtml('#fcc20f')
    $table.DefaultCellStyle.SelectionForeColor=$ink
    $table.AlternatingRowsDefaultCellStyle.BackColor=[Drawing.ColorTranslator]::FromHtml('#c0d4a7')
    $fieldList=@(
        @{Key='比赛日期'; Title='比赛日期'; Weight=13; Min=102}
        @{Key='赛马场'; Title='赛马场'; Weight=7; Min=62}
        @{Key='场次'; Title='场次'; Weight=6; Min=48}
        @{Key='比赛名称'; Title='比赛名称'; Weight=25; Min=150}
        @{Key='post'; Title='日本 / 北京'; Weight=17; Min=102}
        @{Key='场地类型'; Title='场地'; Weight=7; Min=55}
        @{Key='距离米'; Title='距离 (m)'; Weight=8; Min=74}
        @{Key='赛事等级'; Title='等级'; Weight=9; Min=62}
        @{Key='头数'; Title='头数'; Weight=6; Min=55}
        if ($result.Mode -ne 'g') { @{Key='马号'; Title='马号'; Weight=6; Min=46} }
        @{Key='马名'; Title='马名'; Weight=24; Min=145}
        switch ($result.Mode) {
            'result' {
                @{Key='名次'; Title='名次'; Weight=7; Min=50}
                @{Key='完赛时间'; Title='完赛时间'; Weight=12; Min=75}
            }
            'deba' { @{Key='骑师'; Title='骑师'; Weight=13; Min=76} }
            'g' { @{Key='练马师'; Title='练马师'; Weight=14; Min=80} }
        }
        @{Key='matches'; Title='命中条件'; Weight=48; Min=175}
    )
    foreach ($field in $fieldList) {
        $column=[Windows.Forms.DataGridViewTextBoxColumn]::new()
        $column.Name=$field.Key
        $column.HeaderText=$field.Title
        $column.FillWeight=$field.Weight
        $column.MinimumWidth=$field.Min
        if ($field.Key -in @('matches','比赛名称','赛事等级')) { $column.DefaultCellStyle.WrapMode='True' }
        [void]$table.Columns.Add($column)
    }
    Set-PreviewRows $table $rows $fieldList $result.Mode
    if ($rows.Count) {
        $table.AutoSizeRowsMode='DisplayedCellsExceptHeaders'
        $layout.Controls.Add($table,0,2)
    }
    else {
        $empty=[Windows.Forms.Label]::new()
        $empty.Text='本次没有匹配的记录。'
        $empty.Dock='Fill'
        $empty.TextAlign='MiddleCenter'
        $empty.BorderStyle='FixedSingle'
        $empty.Margin=[Windows.Forms.Padding]::new(12,0,12,0)
        $layout.Controls.Add($empty,0,2)
        $preview.Add_Disposed({ $table.Dispose() }.GetNewClosure())
    }

    $footer=[Windows.Forms.Panel]::new()
    $footer.Dock='Fill'
    $footer.Margin=[Windows.Forms.Padding]::new(12,4,12,3)
    $info=[Windows.Forms.Label]::new()
    $info.Text=[IO.Path]::GetFileName($result.CsvPath)
    $info.Dock='Fill'
    $info.TextAlign='MiddleLeft'
    $info.AutoEllipsis=$true
    $buttons=[Windows.Forms.Panel]::new()
    $buttons.Dock='Right'
    $buttons.Width=366
    $sort=Place ([Windows.Forms.CheckBox]::new()) $buttons 0 5 151 30
    $sort.Text='按开赛时间排序'
    $sort.Enabled=@($rows | Where-Object 日本开赛时间).Count -gt 0
    $sort.Add_CheckedChanged({
        $orderedRows=if ($sort.Checked) {
            @($rows | Sort-Object { if ($_.日本开赛时间) { $_.日本开赛时间 } else { '9999-12-31 23:59' } },
                比赛日期,赛马场,{[int]$_.场次},{[int]$_.马号},马名)
        } else { $rows }
        Set-PreviewRows $table @($orderedRows) $fieldList $result.Mode
    }.GetNewClosure())
    $saveImage=Action $buttons '导出全图' 158 5 114 30
    $saveImage.BackColor=$yellow
    $saveImage.FlatAppearance.MouseOverBackColor=$yellow
    $close=Action $buttons '关闭' 281 5 85 30
    $close.DialogResult='Cancel'
    $preview.CancelButton=$close
    $footer.Controls.Add($info)
    $footer.Controls.Add($buttons)
    $layout.Controls.Add($footer,0,3)

    $saveImage.Add_Click({
        $dialog=[Windows.Forms.SaveFileDialog]::new()
        try {
            $dialog.Title='导出完整结果图'
            $dialog.Filter='PNG 图像 (*.png)|*.png'
            $dialog.DefaultExt='png'
            $dialog.InitialDirectory=Split-Path -Parent $result.CsvPath
            $dialog.FileName=[IO.Path]::GetFileNameWithoutExtension($result.CsvPath)+'.png'
            if ($dialog.ShowDialog($preview) -ne 'OK') { return }
            $info.Text='正在渲染全部记录…'
            $preview.Refresh()
            Write-PreviewImage $dialog.FileName $table $result $label $races.Count $span
            $info.Text='已导出 '+[IO.Path]::GetFileName($dialog.FileName)
        } catch { $info.Text="导出全图失败：$($_.Exception.Message)" }
        finally { $dialog.Dispose() }
    }.GetNewClosure())
    if ($circuit -eq 'NAR') {
        Set-WindowPalette @(Get-WindowPalette $preview) $true
        if ($rows.Count) {
            $table.BackgroundColor=$ink
            $table.GridColor=Convert-AppColor $table.GridColor $true
            $table.ColumnHeadersDefaultCellStyle.BackColor=$white
            $table.ColumnHeadersDefaultCellStyle.ForeColor=$ink
            $table.ColumnHeadersDefaultCellStyle.SelectionBackColor=$white
            $table.ColumnHeadersDefaultCellStyle.SelectionForeColor=$ink
            $table.DefaultCellStyle.BackColor=$ink
            $table.DefaultCellStyle.ForeColor=$white
            $table.DefaultCellStyle.SelectionBackColor=Convert-AppColor $yellow $true
            $table.DefaultCellStyle.SelectionForeColor=$white
            $table.AlternatingRowsDefaultCellStyle.BackColor=Convert-AppColor $table.AlternatingRowsDefaultCellStyle.BackColor $true
        }
    }
    if ($rows.Count) { $preview.Add_Shown({ $table.ClearSelection() }.GetNewClosure()) }
    return $preview
}

function Show-RacePreview($owner, $result) {
    $preview=New-RacePreview $owner $result
    try { [void]$preview.ShowDialog($owner) } finally { $preview.Dispose() }
}

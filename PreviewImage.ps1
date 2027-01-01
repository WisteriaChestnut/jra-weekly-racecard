function Get-PodiumColor([string]$rank) {
    switch ($rank.Trim()) {
        '1' { return [Drawing.ColorTranslator]::FromHtml('#d4af37') }
        '2' { return [Drawing.ColorTranslator]::FromHtml('#c0c0c0') }
        '3' { return [Drawing.ColorTranslator]::FromHtml('#cd7f32') }
    }
    return [Drawing.Color]::Empty
}

function Write-PreviewImage([string]$path, $table, $metadata, [string]$label, [int]$raceCount, [string]$period) {
    $width=1680
    $frame=8
    $left=24
    $gridWidth=$width-2*$left
    $gridTop=155
    $headHeight=30
    $widths=[Collections.Generic.List[int]]::new()
    $weights=0.0
    $minimumWidth=0
    foreach ($column in $table.Columns) {
        $weights+=$column.FillWeight
        $minimumWidth+=$column.MinimumWidth
    }
    $extraWidth=[Math]::Max(0,$gridWidth-$minimumWidth)
    $used=0
    for ($i=0; $i -lt $table.Columns.Count; $i++) {
        $w=if ($i -eq $table.Columns.Count-1) { $gridWidth-$used }
            else { $table.Columns[$i].MinimumWidth+[int][Math]::Floor($extraWidth*$table.Columns[$i].FillWeight/$weights) }
        $widths.Add($w)
        $used+=$w
    }

    $body=[Drawing.Font]::new('Microsoft YaHei UI',14,[Drawing.FontStyle]::Regular,[Drawing.GraphicsUnit]::Pixel)
    $heading=[Drawing.Font]::new('Microsoft YaHei UI',14,[Drawing.FontStyle]::Bold,[Drawing.GraphicsUnit]::Pixel)
    $metricFont=[Drawing.Font]::new('Microsoft YaHei UI',20,[Drawing.FontStyle]::Bold,[Drawing.GraphicsUnit]::Pixel)
    $titleFont=[Drawing.Font]::new('Microsoft YaHei UI',28,[Drawing.FontStyle]::Bold,[Drawing.GraphicsUnit]::Pixel)
    $logoFont=[Drawing.Font]::new('Arial Black',32,[Drawing.FontStyle]::Regular,[Drawing.GraphicsUnit]::Pixel)
    $wrap=[Drawing.StringFormat]::new()
    $wrap.Trimming=[Drawing.StringTrimming]::None
    $brushes=@{}
    $inverse=(Get-SelectedCircuit $metadata) -eq 'NAR'
    foreach ($hex in @('#000000','#ffffff','#b3bd95','#8c9ae0','#9ab6c8','#a5b8c0','#c0d4a7','#fcc20f')) {
        $brushes[$hex]=[Drawing.SolidBrush]::new((Convert-AppColor ([Drawing.ColorTranslator]::FromHtml($hex)) $inverse))
    }
    $podium=@{}
    foreach ($rank in '1','2','3') { $podium[$rank]=[Drawing.SolidBrush]::new((Get-PodiumColor $rank)) }
    $heights=[Collections.Generic.List[int]]::new()

    try {
        $sample=[Drawing.Bitmap]::new(1,1)
        $measure=[Drawing.Graphics]::FromImage($sample)
        try {
            $height=$gridTop+$headHeight+46
            foreach ($row in $table.Rows) {
                $rowHeight=30
                for ($i=0; $i -lt $widths.Count; $i++) {
                    $text=[string]$row.Cells[$i].Value
                    if ($text) {
                        $measured=$measure.MeasureString($text,$body,$widths[$i]-16,$wrap)
                        $rowHeight=[Math]::Max($rowHeight,[int][Math]::Ceiling($measured.Height)+10)
                    }
                }
                $heights.Add($rowHeight)
                $height+=$rowHeight
            }
            if (!$table.RowCount) { $height+=40 }
        } finally { $measure.Dispose(); $sample.Dispose() }

        $image=[Drawing.Bitmap]::new($width,$height,[Drawing.Imaging.PixelFormat]::Format24bppRgb)
        try {
            $paint=[Drawing.Graphics]::FromImage($image)
            try {
                $paint.TextRenderingHint=[Drawing.Text.TextRenderingHint]::AntiAliasGridFit
                $paint.Clear($brushes['#000000'].Color)
                $paint.FillRectangle($brushes['#ffffff'],$frame,65,$width-2*$frame,$height-65-$frame)
                $paint.DrawString((Get-SelectedCircuit $metadata),$logoFont,$brushes['#ffffff'],24,12)
                $paint.DrawString($label,$titleFont,$brushes['#ffffff'],137,14)
                if ($metadata.Partial) {
                    $paint.FillRectangle($brushes['#fcc20f'],$width-132,20,108,28)
                    $paint.DrawString('部分结果',$heading,$brushes['#000000'],($width-110),24)
                }

                $cards=@(
                    @{ Caption='匹配记录'; Value="$($table.RowCount) 条"; W=217; Color='#b3bd95' }
                    @{ Caption='涉及赛事'; Value="$raceCount 场"; W=217; Color='#8c9ae0' }
                    @{ Caption='比赛日期'; Value=$period; W=$gridWidth-454; Color='#9ab6c8' }
                )
                $x=$left
                foreach ($card in $cards) {
                    $paint.FillRectangle($brushes['#000000'],$x,80,$card.W,62)
                    $paint.FillRectangle($brushes['#ffffff'],($x+1),81,($card.W-2),23)
                    $paint.FillRectangle($brushes[$card.Color],($x+1),105,($card.W-2),36)
                    $paint.DrawString($card.Caption,$heading,$brushes['#000000'],($x+9),84)
                    $paint.DrawString($card.Value,$metricFont,$brushes['#000000'],($x+9),109)
                    $x+=$card.W+10
                }
                $paint.FillRectangle($brushes['#000000'],$left,$gridTop,$gridWidth,$headHeight)
                $x=$left
                foreach ($column in $table.Columns) {
                    $paint.DrawString($column.HeaderText,$heading,$brushes['#ffffff'],($x+8),($gridTop+6))
                    $x+=$widths[$column.Index]
                }
                $y=$gridTop+$headHeight
                foreach ($row in $table.Rows) {
                    $h=$heights[$row.Index]
                    $background=if ($row.Index % 2) { $brushes['#c0d4a7'] } else { $brushes['#ffffff'] }
                    $paint.FillRectangle($background,$left,$y,$gridWidth,$h)
                    $x=$left
                    for ($i=0; $i -lt $widths.Count; $i++) {
                        $value=[string]$row.Cells[$i].Value
                        $rank=$value.Trim()
                        $textInk=$brushes['#000000']
                        if ($table.Columns[$i].Name -eq '名次' -and $podium.ContainsKey($rank)) {
                            $paint.FillRectangle($podium[$rank],$x,$y,$widths[$i],$h)
                            $textInk=[Drawing.Brushes]::Black
                        }
                        $paint.FillRectangle($brushes['#a5b8c0'],$x,($y+$h-1),$widths[$i],1)
                        if ($i) { $paint.FillRectangle($brushes['#a5b8c0'],$x,$y,1,$h) }
                        $area=[Drawing.RectangleF]::new(($x+8),($y+5),($widths[$i]-16),($h-8))
                        $paint.DrawString($value,$body,$textInk,$area,$wrap)
                        $x+=$widths[$i]
                    }
                    $y+=$h
                }
                if (!$table.RowCount) {
                    $paint.DrawString('本次没有匹配的记录。',$body,$brushes['#000000'],($left+8),($y+9))
                    $y+=40
                }
                $paint.DrawString([IO.Path]::GetFileName($metadata.CsvPath),$body,$brushes['#000000'],$left,($y+13))
            } finally { $paint.Dispose() }

            $temp=Join-Path (Split-Path -Parent $path) ([guid]::NewGuid().ToString()+'.tmp')
            try {
                $image.Save($temp,[Drawing.Imaging.ImageFormat]::Png)
                if ([IO.File]::Exists($path)) { [IO.File]::Replace($temp,$path,[NullString]::Value) }
                else { [IO.File]::Move($temp,$path) }
            } finally { [IO.File]::Delete($temp) }
        } finally { $image.Dispose() }
    } finally {
        foreach ($brush in $brushes.Values) { $brush.Dispose() }
        foreach ($brush in $podium.Values) { $brush.Dispose() }
        foreach ($font in $body,$heading,$metricFont,$titleFont,$logoFont) { $font.Dispose() }
        $wrap.Dispose()
    }
}

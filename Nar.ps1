$narBase='https://southzone.sakura.ne.jp/nar/'
$narReportModes=@{
    deba=@{Label='出马表'; CsvName='nar_deba.csv'; Prefix='NAR'; Fields=$reportModes.deba.Fields+@('馬主名','生産者名')}
    result=@{Label='结果表'; CsvName='nar_result.csv'; Prefix='NAR'; Fields=$reportModes.result.Fields+@('馬主名','生産者名')}
}
$narVenueCodes=@{
    帯広ば=3; 帯広=3; 門別=36; 盛岡=10; 水沢=11; 浦和=18; 船橋=19; 大井=20; 川崎=21
    金沢=22; 笠松=23; 名古屋=24; 園田=27; 姫路=28; 高知=31; 佐賀=32
}

function Get-NarRaceUrl($row,[string]$mode) {
    $code=$narVenueCodes[$row.'競馬場']
    if (!$code) { return }
    $page=if ($mode -eq 'result') { 'RaceMarkTable' } else { 'DebaTable' }
    $date=[Uri]::EscapeDataString($row.'レース日'.Replace('-','/'))
    return "https://www.keiba.go.jp/KeibaWeb/TodayRaceInfo/$page"+'?k_raceDate='+$date+'&k_raceNo='+$row.'レース番号'+'&k_babaCode='+$code
}

function Read-NarRaceMetadata([string]$page,$row,[string]$url,[string]$mode) {
    $header=[regex]::Match($page,'(?is)<h4\b[^>]*>([^<]*\d{1,2}:\d{2}\s*発走[^<]*)</h4>')
    $detail=[regex]::Match($page,'(?is)<ul\b[^>]*class="dataArea"[^>]*>(.*?)</ul>')
    if (!$header.Success -and !$detail.Success) { return }
    $time=[regex]::Match($header.Groups[1].Value,'(\d{1,2}:\d{2})\s*発走')
    $jp=''; $cn=''
    if ($time.Success) {
        $when=[datetime]::ParseExact("$($row.'レース日') $($time.Groups[1].Value)",'yyyy-MM-dd H:mm',[Globalization.CultureInfo]::InvariantCulture)
        $jp=$when.ToString('yyyy-MM-dd HH:mm')
        $cn=$when.AddHours(-1).ToString('yyyy-MM-dd HH:mm')
    }
    $surface=[regex]::Match((ConvertFrom-HtmlFragment $detail.Groups[1].Value),'ダート|芝|障害')
    $surfaces=@{ダート='泥地';芝='草地';障害='障碍'}
    $grade=[regex]::Match($row.'レース名'.Normalize([Text.NormalizationForm]::FormKC),'(?<![A-Za-z])(?:Jpn|G|S)(?:III|II|I|[123])(?![A-Za-z])')
    $count=$null; $starters=$null
    if ($mode -eq 'deba') {
        $horses=[regex]::Matches($page,'class="horseNum">\s*(\d+)\s*</td>')
        if ($horses.Count) { $count=@($horses | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique).Count }
    } else {
        $finishes=@(foreach ($entry in [regex]::Matches($page,'(?is)<tr\b[^>]*>\s*<td class="a">\s*([^<]+)</td>(.*?)</tr>')) {
            if ($entry.Groups[2].Value -notmatch 'class="d horseName"') { continue }
            $entry.Groups[1].Value.Trim()
        })
        if ($finishes.Count) { $starters=@($finishes | Where-Object { $_ -match '^\d+$|中止|失格|降着' }).Count }
    }
    return @{
        日本开赛时间=$jp; 北京开赛时间=$cn; 赛事资料链接=$url; 名单头数=$count; 出赛头数=$starters
        场地类型=$(if ($surface.Success) { $surfaces[$surface.Value] })
        赛事等级=$(if ($grade.Success) { $grade.Value })
    }
}

function Read-NarRows([string]$text,[string]$mode) {
    $headers=[string[]]$narReportModes[$mode].Fields.Clone()
    if ($mode -eq 'deba') { $headers[2]='R' }
    foreach ($row in (ConvertFrom-RaceCsv $text $headers)) {
        if ($mode -eq 'deba') { $row | Add-Member -NotePropertyName レース番号 -NotePropertyValue $row.R }
        $num=[regex]::Match($row.'距離'.Normalize([Text.NormalizationForm]::FormKC),'\d+')
        $row.'距離'=$num.Value
        $row
    }
}

function Get-NarRows([string]$url,[string]$mode,[switch]$Refresh) {
    Test-RunCancellation
    $cache=Join-Path $PSScriptRoot 'nar-cache'
    $hasher=[Security.Cryptography.SHA256]::Create()
    try { $key=[BitConverter]::ToString($hasher.ComputeHash([Text.Encoding]::UTF8.GetBytes($url))).Replace('-','') }
    finally { $hasher.Dispose() }
    $file=Join-Path $cache "$key.csv"
    if (!$Refresh -and (Test-Path -LiteralPath $file) -and (Get-Item -LiteralPath $file).LastWriteTimeUtc -gt [datetime]::UtcNow.AddMinutes(-10)) {
        try { $stored=@(Read-NarRows ([IO.File]::ReadAllText($file)) $mode); return $stored }
        catch { Test-RunCancellation }
    }
    $body=Get-JraText $url -CsvName $narReportModes[$mode].CsvName
    $rows=@(Read-NarRows $body $mode)
    $null=[IO.Directory]::CreateDirectory($cache)
    $temp=$file+'.'+[guid]::NewGuid().ToString('N')+'.tmp'
    try {
        [IO.File]::WriteAllText($temp,$body,[Text.UTF8Encoding]::new($true))
        if ([IO.File]::Exists($file)) { [IO.File]::Replace($temp,$file,[NullString]::Value) }
        else { [IO.File]::Move($temp,$file) }
    } catch [IO.IOException] {
        # A concurrent run may have populated the cache. The downloaded rows remain usable.
    } finally { [IO.File]::Delete($temp) }
    return $rows
}

function New-NarQueryUrl([string]$role,[string]$name,[string]$comparison,[string]$mode) {
    $field=if ($role -eq 'stable') { 'stable_name' } else { $role }
    $word=[Uri]::EscapeDataString($name)
    return $narBase+"search.php?where=$field&where_text=$word&search_type=$comparison&output_type=$mode&output_format=csv"
}

function Start-NarRacePage($curl,[string]$url) {
    $temp=[IO.Path]::GetTempFileName()
    try {
        $argsForPage='-fsSL --max-time 8 -o "'+$temp+'" "'+$url+'"'
        $process=Start-Process -FilePath $curl.Source -ArgumentList $argsForPage -WindowStyle Hidden -PassThru
        return @{Url=$url;File=$temp;Process=$process}
    } catch { [IO.File]::Delete($temp); throw }
}

function Close-NarRacePage($item) {
    if (!$item.Process.HasExited) { $item.Process.Kill(); $item.Process.WaitForExit() }
    $item.Process.Dispose()
    [IO.File]::Delete($item.File)
}

function Add-NarMetadata($records,[string]$mode) {
    $groups=@($records.Values | Group-Object -Property { Get-RaceSchemeKey $_.Row })
    $curl=Get-Command curl.exe -ErrorAction SilentlyContinue
    if (!$curl) { return $groups.Count }
    $missing=0
    for ($start=0;$start -lt $groups.Count;$start+=3) {
        Set-RunStage "正在读取 NAR 赛事资料：$start / $($groups.Count) 场…"
        $batch=@(for ($i=$start;$i -lt [Math]::Min($start+3,$groups.Count);$i++) {
            $group=$groups[$i]
            $url=Get-NarRaceUrl $group.Group[0].Row $mode
            if (!$url) { $missing++; continue }
            try {
                $item=Start-NarRacePage $curl $url
                $item.Group=$group
                $item
            } catch { $missing++ }
        })
        try {
            foreach ($item in $batch) {
                Test-RunCancellation
                try {
                    $item.Process.WaitForExit()
                    if ($item.Process.ExitCode) { $missing++; continue }
                    $page=[IO.File]::ReadAllText($item.File,[Text.Encoding]::UTF8)
                    $row=$item.Group.Group[0].Row
                    $metadata=Read-NarRaceMetadata $page $row $item.Url $mode
                    if (!$metadata) { $missing++; continue }
                    if ($mode -eq 'result' -and !$metadata.日本开赛时间) {
                        $schedule=$null
                        try {
                            $schedule=Start-NarRacePage $curl (Get-NarRaceUrl $row 'deba')
                            $schedule.Process.WaitForExit()
                            if (!$schedule.Process.ExitCode) {
                                $planned=Read-NarRaceMetadata ([IO.File]::ReadAllText($schedule.File,[Text.Encoding]::UTF8)) $row $schedule.Url 'deba'
                                if ($planned.日本开赛时间) {
                                    $metadata.日本开赛时间=$planned.日本开赛时间
                                    $metadata.北京开赛时间=$planned.北京开赛时间
                                    $metadata.赛事资料链接+=" | $($schedule.Url)"
                                }
                            }
                        } catch { } finally { if ($schedule) { Close-NarRacePage $schedule } }
                    }
                    if (!$metadata.日本开赛时间) { $missing++ }
                    foreach ($entry in $item.Group.Group) { $entry.Metadata=$metadata }
                } catch { $missing++ }
            }
        } finally {
            foreach ($item in $batch) { Close-NarRacePage $item }
        }
    }
    return $missing
}

function Fetch-NarCsv($settings,[switch]$RefreshRaceCache) {
    $mode=Get-SelectedMode $settings
    $searches=Get-SearchSettings $settings
    $roles=@(Get-EffectiveSearchRoles $searches $mode 'NAR')
    $roots=@(Clean-Names $settings.LineageRoots)
    if (!$roles.Count -and !$roots.Count) { throw '请至少填写一项 NAR 支持的查询条件。' }
    $records=@{}
    $failures=[Collections.Generic.List[string]]::new()
    foreach ($role in $roles) {
        foreach ($name in $searches[$role]) {
            Set-RunStage "正在查询 NAR $($searchLabels[$role])：$name…"
            $word=if ($role -eq 'owner_name' -and $name -eq 'サラブレッドクラブ・ラフィアン') { 'ラフィアン' } else { $name }
            $comparison=if ($role -in @('father_name','bms_name')) { 'eq' } else { 'in' }
            $url=New-NarQueryUrl $role $word $comparison $mode
            try { $rows=@(Get-NarRows $url $mode -Refresh:$RefreshRaceCache) }
            catch { Test-RunCancellation; $failures.Add("$($searchLabels[$role])「$name」：$($_.Exception.Message)"); continue }
            foreach ($row in $rows) { Add-RaceRecord $records $row $role $name $url }
        }
    }
    $candidates=@(Get-LineageCandidates $roots $failures)
    foreach ($group in ($candidates | Group-Object Mother)) {
        Set-RunStage "正在核对 NAR 母马「$($group.Name)」的出赛名单…"
        $url=New-NarQueryUrl 'mother_name' $group.Name 'eq' $mode
        try { $rows=@(Get-NarRows $url $mode -Refresh:$RefreshRaceCache) }
        catch { Test-RunCancellation; $failures.Add("牝系母马 $($group.Name)：$($_.Exception.Message)"); continue }
        foreach ($row in $rows) {
            $confirmed=@($group.Group | Where-Object { $_.Name -ceq $row.'馬名' -and $_.Mother -ceq $row.'母名' })
            if ($confirmed.Count) { Add-RaceRecord $records $row '' '' $url $confirmed }
        }
    }
    $missing=Add-NarMetadata $records $mode
    Set-RunStage "已匹配 $($records.Count) 条 NAR 记录，正在导出…"
    $path=Export-RaceRecords $records $settings.Folder ($failures.Count -gt 0) $narReportModes[$mode]
    $status=if ($failures.Count) { '部分完成' } else { '完成' }
    $lineageCount=@($records.Values | Where-Object { $_.Lineages.Count }).Count
    $lines=@("$status（NAR $($narReportModes[$mode].Label)）：去重后 $($records.Count) 条，牝系命中 $lineageCount 条。",$path)
    if ($failures.Count) { $lines+=$failures.ToArray() }
    if ($missing) { $lines+="$missing 场的赛事资料未完整取得，相关字段留空。" }
    return [pscustomobject]@{ Message=$lines -join [Environment]::NewLine; CsvPath=$path; Mode=$mode; Circuit='NAR'; Partial=$failures.Count -gt 0 }
}

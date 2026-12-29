$raceMetadataColumns=@('日本开赛时间','北京开赛时间','场地类型','赛事等级','名单头数','出赛头数','赛事资料链接')

function Get-RaceSchemeKey($row) {
    "$($row.'レース日'.Substring(2,2))|$([int]$row.'レース日'.Substring(8,2))|$($row.'競馬場')|$([int]$row.'レース番号')"
}

function Read-RaceMetadata($page, [string]$date, [string]$raceName, [string]$url) {
    $first=[regex]::Match($page,'(?is)<div class="RaceData01">\s*(.*?)</div>')
    $second=[regex]::Match($page,'(?is)<div class="RaceData02">\s*(.*?)</div>')
    if (!$first.Success) { return }
    $time=[regex]::Match((ConvertFrom-HtmlFragment $first.Groups[1].Value),'(\d{1,2}:\d{2})発走')
    $surface=[regex]::Match((ConvertFrom-HtmlFragment $first.Groups[1].Value),'(芝|ダート|ダ|障害|障)\s*\d+m')
    $surfaceNames=@{芝='草地';ダート='泥地';ダ='泥地';障害='障碍';障='障碍'}
    $count=[regex]::Match((ConvertFrom-HtmlFragment $second.Groups[1].Value),'(\d+)\s*頭')
    $grade=[regex]::Match($raceName,'(?:J[・.]G(?:III|II|I)|G(?:III|II|I)|G[123]|[ⅠⅡⅢ]|L)$')
    $category=[regex]::Match($second.Groups[1].Value,'>([123]勝クラス|[0-9]+万下|未勝利|新馬|オープン)<')
    $jp=''; $cn=''
    if ($time.Success) {
        $local=[datetime]::ParseExact("$date $($time.Groups[1].Value)",'yyyy-MM-dd H:mm',[Globalization.CultureInfo]::InvariantCulture)
        $jp=$local.ToString('yyyy-MM-dd HH:mm')
        $cn=$local.AddHours(-1).ToString('yyyy-MM-dd HH:mm')
    }
    return [pscustomobject]@{
        日本开赛时间=$jp; 北京开赛时间=$cn
        场地类型=$(if ($surface.Success) { $surfaceNames[$surface.Groups[1].Value] })
        赛事等级=$(if ($grade.Success) { $grade.Value } elseif ($category.Success) { $category.Groups[1].Value })
        名单头数=$(if ($count.Success) { $count.Groups[1].Value })
        赛事资料链接=$url
    }
}

function Add-RaceMetadata($records,[string]$mode,$snapshotRows) {
    if (!$records.Count) { return 0 }
    Set-RunStage '正在读取开赛时间和场地资料…'
    $groups=@($records.Values | Group-Object -Property { Get-RaceSchemeKey $_.Row })
    $counts=@{}
    if ($mode -ne 'deba') {
        if (!$snapshotRows.Count) {
            try { $snapshotRows=(Get-RaceSnapshot $mode).Rows }
            catch { Test-RunCancellation }
        }
        foreach ($item in $snapshotRows) {
            $key=Get-RaceSchemeKey $item
            if (!$counts.ContainsKey($key)) { $counts[$key]=0 }
            if ($mode -eq 'g' -or $item.'着順' -notin @('取消','除外','取','除')) { $counts[$key]++ }
        }
        $countField=if ($mode -eq 'result') { '出赛头数' } else { '名单头数' }
        foreach ($group in $groups) {
            if ($counts.ContainsKey($group.Name)) {
                foreach ($entry in $group.Group) { $entry.Metadata=@{ $countField=$counts[$group.Name] } }
            }
        }
    }
    $races=@{}
    try {
        $null=Get-ListedHorseIndex $mode (Get-RaceBulkUrl $mode 'html') $races
    } catch {
        Test-RunCancellation
        return $groups.Count
    }

    $curl=Get-Command curl.exe -ErrorAction SilentlyContinue
    if (!$curl) { return $groups.Count }
    $failed=0
    for ($start=0; $start -lt $groups.Count; $start+=3) {
            Set-RunStage "正在读取赛事资料：$start / $($groups.Count) 场…"
            $pending=@(for ($i=$start; $i -lt [Math]::Min($start+3,$groups.Count); $i++) {
                $group=$groups[$i]
                if ($races[$group.Name] -notmatch '[?&]c=(\d{10})$') { $failed++; continue }
                $code=$Matches[1]
                $page=if ($mode -eq 'result') { 'result.html' } else { 'shutuba.html' }
                $url="https://race.netkeiba.com/race/$page"+'?race_id=20'+$code
                $temp=[IO.Path]::GetTempFileName()
                $params='-fsSL --retry 1 --retry-all-errors --max-time 9 -A "Mozilla/5.0" -o "'+$temp+'" "'+$url+'"'
                try {
                    $process=Start-Process -FilePath $curl.Source -ArgumentList $params -WindowStyle Hidden -PassThru
                    @{ Group=$group; Url=$url; Process=$process; File=$temp }
                } catch { [IO.File]::Delete($temp); $failed++ }
            })
            try { foreach ($item in $pending) {
                Test-RunCancellation
                try {
                    $item.Process.WaitForExit()
                    if ($item.Process.ExitCode) { $failed++; continue }
                    $page=[IO.File]::ReadAllText($item.File,[Text.Encoding]::UTF8)
                    $row=$item.Group.Group[0].Row
                    $metadata=Read-RaceMetadata $page $row.'レース日' $row.'レース名' $item.Url
                    if (!$metadata) { $failed++; continue }
                    if ($mode -eq 'g') { $metadata.名单头数=$counts[$item.Group.Name] }
                    if ($mode -eq 'result') { $metadata | Add-Member -NotePropertyName 出赛头数 -NotePropertyValue $counts[$item.Group.Name] }
                    if (!$metadata.日本开赛时间 -or !$metadata.场地类型) { $failed++ }
                    foreach ($entry in $item.Group.Group) { $entry.Metadata=$metadata }
                } catch { $failed++ }
            } } finally {
                foreach ($item in $pending) {
                    if (!$item.Process.HasExited) { $item.Process.Kill(); $item.Process.WaitForExit() }
                    $item.Process.Dispose()
                    [IO.File]::Delete($item.File)
                }
            }
    }
    return $failed
}

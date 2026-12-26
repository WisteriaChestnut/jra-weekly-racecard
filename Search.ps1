function Add-RaceRecord($records, $row, $role, $name, $url, $lineages) {
    $key = @($row.'レース日',$row.'競馬場',$row.'レース番号',$row.'馬名') -join [char]31
    if (!$records.ContainsKey($key)) {
        $records[$key] = @{ Row = $row; Hits = @{}; Lineages = @(); Urls = [Collections.Generic.HashSet[string]]::new() }
    }
    $entry = $records[$key]
    if ($role) {
        if (!$entry.Hits.ContainsKey($role)) { $entry.Hits[$role] = [Collections.Generic.HashSet[string]]::new() }
        [void]$entry.Hits[$role].Add($name)
    }
    if ($lineages) { $entry.Lineages += $lineages }
    [void]$entry.Urls.Add($url)
}

function Fetch-Csv($settings, [switch]$RefreshRaceCache) {
    $searches = Get-SearchSettings $settings
    $records = @{}
    $sourceRequests = 0
    $detailRequests = 0
    $bulkStatus = ''
    $failures = [Collections.Generic.List[string]]::new()
    $rootInputs = @(Clean-Names $settings.LineageRoots)
    $activeRoles = @($searchLabels.Keys | Where-Object { $searches[$_].Count })
    if (!$activeRoles.Count -and !$rootInputs.Count) { throw '请至少填写一项查询条件。' }
    if ($rootInputs.Count) { Set-RunStage '正在建立牝系后代名单…' }
    $candidateGroups = @(Get-LineageCandidates $rootInputs $failures | Group-Object -Property Name -CaseSensitive)
    $lineageByName = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    foreach ($group in $candidateGroups) { $lineageByName.Add($group.Name,$group.Group) }
    $bulkRoles = @($bulkFields.Keys | Where-Object { $searches[$_].Count })
    if ($bulkRoles.Count -or $lineageByName.Count) {
        Set-RunStage '正在读取本期出马表…'
        $snapshot = Get-RaceSnapshot -Refresh:$RefreshRaceCache
        Set-RunStage "正在筛选 $($snapshot.Rows.Count) 条出马记录…"
        $bulkStatus = if ($snapshot.Cached) { '全量出马表使用缓存' } else { '全量出马表现取' }
        $bulkStatus += "（$($snapshot.Rows.Count) 条）"
        $lineageMatches = @(foreach ($row in $snapshot.Rows) {
            foreach ($role in $bulkRoles) {
                foreach ($name in $searches[$role]) {
                    if (([string]$row.($bulkFields[$role])).IndexOf($name,[StringComparison]::OrdinalIgnoreCase) -ge 0) {
                        Add-RaceRecord $records $row $role $name $bulkUrl
                    }
                }
            }
            if ($lineageByName.ContainsKey($row.'馬名')) {
                $matchesForRow = @($lineageByName[$row.'馬名'] | Where-Object { $_.Mother -ceq $row.'母名' })
                if ($matchesForRow.Count) {
                    [pscustomobject]@{ Key = Get-RaceKey $row; Row = $row; Matches = $matchesForRow }
                }
            }
        })
        if ($lineageMatches.Count) {
            try { $directory = Get-RaceDirectory }
            catch {
                $failures.Add("牝系赛事核对未完成：$($_.Exception.Message)")
                $directory = @{}
            }
            foreach ($group in ($lineageMatches | Group-Object -Property Key)) {
                Set-RunStage "正在核对牝系候选赛事：$($group.Name)…"
                $detailUrl = $directory[$group.Name]
                if (!$detailUrl) { $failures.Add("赛事目录缺少候选场次：$($group.Name)"); continue }
                $detailRequests++
                try { $ids = Get-RaceHorseIds $detailUrl }
                catch { $failures.Add($_.Exception.Message); continue }
                foreach ($candidate in $group.Group) {
                    $name = $candidate.Row.'馬名'
                    $confirmed = @($candidate.Matches | Where-Object {
                        $ids.ContainsKey($name) -and $ids[$name].Contains($_.Id)
                    })
                    if (!$confirmed.Count) {
                        $failures.Add("赛事详情未核实 $name：$detailUrl")
                        continue
                    }
                    Add-RaceRecord $records $candidate.Row '' '' $bulkUrl $confirmed
                    Add-RaceRecord $records $candidate.Row '' '' $detailUrl
                }
            }
        }
    }
    foreach ($role in @('owner_name','farm_name','color')) {
        foreach ($name in $searches[$role]) {
            Set-RunStage "正在查询$($searchLabels[$role])：$name…"
            $queryName = if ($name -eq 'サラブレッドクラブ・ラフィアン' -and $role -ne 'color') { 'ラフィアン' } else { $name }
            $word = [Uri]::EscapeDataString($queryName)
            $comparison = if ($role -eq 'color' -and $name -cin $coatColors) { 'eq' } else { 'in' }
            $url = $jraBase + "search.php?where=$role&where_text=$word&search_type=$comparison&output_type=deba&output_format=csv"
            $sourceRequests++
            try { $text = Get-JraText $url -Csv }
            catch { $failures.Add("$($searchLabels[$role])「$name」：$($_.Exception.Message)"); continue }
            foreach ($row in @(ConvertFrom-RaceCsv $text)) {
                Add-RaceRecord $records $row $role $name $url
            }
        }
    }


    Set-RunStage "已匹配 $($records.Count) 条出马记录，正在导出…"
    $target = Export-RaceRecords $records $settings.Folder ($failures.Count -gt 0)
    $lineageCount = @($records.Values | Where-Object { $_.Lineages.Count }).Count
    $outcome = if ($failures.Count) { "部分完成（$($failures.Count) 项未能确认）" } else { '完成' }
    $lines = @(
        "${outcome}：去重后 $($records.Count) 条，牝系候选 $($lineageByName.Count) 匹，出马 $lineageCount 条。"
        "$bulkStatus　详情核对 $detailRequests 场，网站专项查询 $sourceRequests 次。"
        $target
    )
    if ($failures.Count) { $lines += $failures.ToArray() }
    return $lines -join [Environment]::NewLine
}

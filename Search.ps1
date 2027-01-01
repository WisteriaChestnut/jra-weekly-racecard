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
    if ((Get-SelectedCircuit $settings) -eq 'NAR') { return (Fetch-NarCsv $settings -RefreshRaceCache:$RefreshRaceCache) }
    $searches = Get-SearchSettings $settings
    $mode = Get-SelectedMode $settings
    $report = $reportModes[$mode]
    $bulkUrl = Get-RaceBulkUrl $mode
    $bulkFields = $report.BulkFields
    $records = @{}
    $sourceRequests = 0
    $detailRequests = 0
    $bulkStatus = ''
    $snapshotRows = @()
    $failures = [Collections.Generic.List[string]]::new()
    $rootInputs = @(Clean-Names $settings.LineageRoots)
    $activeRoles = @(Get-EffectiveSearchRoles $searches $mode)
    if (!$activeRoles.Count -and !$rootInputs.Count) { throw '请至少填写一项当前表型支持的条件。特别登录表不支持骑师查询。' }
    if ($rootInputs.Count) { Set-RunStage '正在建立牝系后代名单…' }
    $candidateGroups = @(Get-LineageCandidates $rootInputs $failures | Group-Object -Property Name -CaseSensitive)
    $lineageByName = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    foreach ($group in $candidateGroups) { $lineageByName.Add($group.Name,$group.Group) }
    $bulkRoles = @($bulkFields.Keys | Where-Object { $searches[$_].Count })
    if ($bulkRoles.Count -or $lineageByName.Count) {
        Set-RunStage "正在读取$($report.Label)…"
        $snapshot = Get-RaceSnapshot $mode -Refresh:$RefreshRaceCache
        $snapshotRows = $snapshot.Rows
        Set-RunStage "正在筛选 $($snapshot.Rows.Count) 条赛事记录…"
        $source = if ($snapshot.Cached) { '使用缓存' } else { '现取' }
        $bulkStatus = "全量$($report.Label)$source（$($snapshot.Rows.Count) 条）"
        $lineageMatches = @(foreach ($row in $snapshot.Rows) {
            foreach ($role in $bulkRoles) {
                foreach ($name in $searches[$role]) {
                    $value=[string]$row.($bulkFields[$role])
                    $matched=if ($role -in @('father_name','bms_name')) { [string]::Equals($value,$name,[StringComparison]::Ordinal) }
                        else { $value.IndexOf($name,[StringComparison]::OrdinalIgnoreCase) -ge 0 }
                    if ($matched) {
                        Add-RaceRecord $records $row $role $name $bulkUrl
                    }
                }
            }
            if ($lineageByName.ContainsKey($row.'馬名')) {
                $matchesForRow = @($lineageByName[$row.'馬名'] | Where-Object { $mode -eq 'result' -or $_.Mother -ceq $row.'母名' })
                if ($matchesForRow.Count) {
                    [pscustomobject]@{ Key = Get-RaceKey $row; Row = $row; Matches = $matchesForRow }
                }
            }
        })
        if ($lineageMatches.Count -and $mode -eq 'deba') {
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
        if ($lineageMatches.Count -and $mode -ne 'deba') {
            Set-RunStage "正在核对$($report.Label)的牝系候选…"
            $lineageUrl = Get-RaceBulkUrl $mode 'html'
            $detailRequests++
            try {
                $index = Get-ListedHorseIndex $mode $lineageUrl
                foreach ($candidate in $lineageMatches) {
                    $key = Get-ListedHorseKey $candidate.Row
                    $confirmed = @($candidate.Matches | Where-Object { $index.ContainsKey($key) -and $index[$key].Contains($_.Id) })
                    if (!$confirmed.Count) {
                        $failures.Add("$($report.Label)未核实 $($candidate.Row.'馬名')：$lineageUrl")
                        continue
                    }
                    Add-RaceRecord $records $candidate.Row '' '' $bulkUrl $confirmed
                    Add-RaceRecord $records $candidate.Row '' '' $lineageUrl
                }
            } catch { $failures.Add("牝系列表核对未完成：$($_.Exception.Message)") }
        }
    }
    foreach ($role in $report.SourceRoles) {
        foreach ($name in $searches[$role]) {
            Set-RunStage "正在查询$($searchLabels[$role])：$name…"
            $queryName = if ($name -eq 'サラブレッドクラブ・ラフィアン' -and $role -ne 'color') { 'ラフィアン' } else { $name }
            $word = [Uri]::EscapeDataString($queryName)
            $comparison = if ($role -in @('father_name','bms_name') -or ($role -eq 'color' -and $name -cin $coatColors)) { 'eq' } else { 'in' }
            $url = $jraBase + "search.php?where=$role&where_text=$word&search_type=$comparison&output_type=$mode&output_format=csv"
            $sourceRequests++
            try { $text = Get-JraText $url -CsvName $report.CsvName }
            catch { $failures.Add("$($searchLabels[$role])「$name」：$($_.Exception.Message)"); continue }
            foreach ($row in @(ConvertFrom-RaceCsv $text $report.Fields)) {
                Add-RaceRecord $records $row $role $name $url
            }
        }
    }


    $metadataMissing=Add-RaceMetadata $records $mode $snapshotRows
    Set-RunStage "已匹配 $($records.Count) 条记录，正在导出…"
    $target = Export-RaceRecords $records $settings.Folder ($failures.Count -gt 0) $report
    $lineageCount = @($records.Values | Where-Object { $_.Lineages.Count }).Count
    $outcome = if ($failures.Count) { "部分完成（$($failures.Count) 项未能确认）" } else { '完成' }
    $lines = @(
        "${outcome}（$($report.Label)）：去重后 $($records.Count) 条，牝系候选 $($lineageByName.Count) 匹，命中 $lineageCount 条。"
        "$bulkStatus　身份核对 $detailRequests 次，网站专项查询 $sourceRequests 次。"
        $target
    )
    if ($failures.Count) { $lines += $failures.ToArray() }
    if ($mode -eq 'g' -and $searches['jockey_name'].Count) { $lines += '特别登录表尚无骑师信息，已跳过骑师条件。' }
    if ($metadataMissing) { $lines += "$metadataMissing 场的开赛时间或场地资料未取得，相应字段留空。" }
    return [pscustomobject]@{
        Message = $lines -join [Environment]::NewLine
        CsvPath = $target
        Mode = $mode
        Circuit = 'JRA'
        Partial = $failures.Count -gt 0
    }
}

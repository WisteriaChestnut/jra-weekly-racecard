function Export-RaceRecords($records, [string]$folderPath, [bool]$partial, $report) {
    $ordered = [Collections.Generic.SortedDictionary[string,object]]::new([StringComparer]::Ordinal)
    foreach ($entry in $records.Values) {
        $row = $entry.Row
        $number = if ($row.'馬番' -match '^\d+$') { [int]$row.'馬番' } else { 999 }
        $sortKey = '{0}|{1}|{2:D3}|{3:D3}|{4}' -f $row.'レース日',$row.'競馬場',([int]$row.'レース番号'),$number,$row.'馬名'
        $ordered.Add($sortKey, $entry)
    }

    $folder = [IO.Directory]::CreateDirectory((Join-Path $folderPath $report.Label)).FullName
    $dates = @($records.Values | ForEach-Object { $_.Row.'レース日' } | Sort-Object -Unique)
    $period = if (!$dates.Count) { (Get-Date -Format 'yyyy-MM-dd') + '_无命中' }
        elseif ($dates.Count -eq 1) { $dates[0] }
        else { $dates[0] + '_' + $dates[-1] }
    $suffix = if ($partial) { '_部分结果' } else { '' }
    $target = Join-Path $folder "JRA_$($report.Label)_$period$suffix.csv"
    $temp = Join-Path $folder ('.' + [guid]::NewGuid() + '.tmp')
    try {
        if ($records.Count) {
            $ordered.Values | ForEach-Object {
                $entry = $_
                $fields = [ordered]@{}
                foreach ($field in $report.Fields) {
                    $value = $entry.Row.$field
                    $fields[$reportColumnNames[$field]] = if ($value -ne '-') { $value } else { '' }
                }
                foreach ($role in $hitColumns.Keys) {
                    $fields[$hitColumns[$role]] = ($entry.Hits[$role] | Sort-Object) -join ' | '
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
            $columns=@($report.Fields | ForEach-Object { $reportColumnNames[$_] })
            ($columns + @($hitColumns.Values) + $lineageColumns + '来源查询链接') -join ',' | Set-Content -LiteralPath $temp -Encoding UTF8
        }
        Test-RunCancellation
        if ([IO.File]::Exists($target)) { [IO.File]::Replace($temp, $target, [NullString]::Value) }
        else { [IO.File]::Move($temp, $target) }
    } finally {
        if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) }
    }
    return $target
}

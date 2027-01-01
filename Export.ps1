function Export-RaceRecords($records, [string]$folderPath, [bool]$partial, $report) {
    $ordered = [Collections.Generic.SortedDictionary[string,object]]::new([StringComparer]::Ordinal)
    foreach ($entry in $records.Values) {
        $row = $entry.Row
        $number = if ($row.'馬番' -match '^\d+$') { [int]$row.'馬番' } else { 999 }
        $sortKey = '{0}|{1}|{2:D3}|{3:D3}|{4}' -f $row.'レース日',$row.'競馬場',([int]$row.'レース番号'),$number,$row.'馬名'
        $ordered.Add($sortKey, $entry)
    }

    $circuit=if ($report.Prefix) { $report.Prefix } else { 'JRA' }
    $folder = [IO.Directory]::CreateDirectory((Get-ReportFolder $folderPath $report.Label $circuit)).FullName
    $roles=@($hitColumns.Keys | Where-Object { if ($circuit -eq 'NAR') { $_ -ne 'color' } else { $_ -ne 'mother_name' } })
    $stamp = Get-Date -Format 'yyyy-MM-dd_HHmmss_fff'
    $suffix = if ($partial) { '_部分结果' } else { '' }
    $name = "${circuit}_$($report.Label)_$stamp$suffix"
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
                foreach ($field in $raceMetadataColumns) { $fields[$field] = $entry.Metadata.$field }
                foreach ($role in $roles) {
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
            ($columns + $raceMetadataColumns + @($roles | ForEach-Object { $hitColumns[$_] }) + $lineageColumns + '来源查询链接') -join ',' | Set-Content -LiteralPath $temp -Encoding UTF8
        }
        Test-RunCancellation
        for ($i=0; ; $i++) {
            $sequence=if ($i) { "_$i" } else { '' }
            $target=Join-Path $folder "$name$sequence.csv"
            try { [IO.File]::Move($temp,$target); break }
            catch [IO.IOException] { if (![IO.File]::Exists($target)) { throw } }
        }
    } finally {
        if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) }
    }
    return $target
}

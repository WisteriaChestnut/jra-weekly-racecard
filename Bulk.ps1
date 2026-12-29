Add-Type -AssemblyName Microsoft.VisualBasic
$jraBase = 'https://southzone.sakura.ne.jp/jra/'
function Get-RaceBulkUrl([string]$mode, [string]$format='csv') {
    return $jraBase + "search.php?where=color&where_text=%E6%AF%9B&search_type=in&output_type=$mode&output_format=$format"
}

function Get-JraText([string]$url, [string]$CsvName) {
    for ($attempt = 0; $attempt -lt 3; $attempt++) {
        Test-RunCancellation
        try {
            $request = [Net.HttpWebRequest]::Create($url)
            $request.UserAgent = 'JRA Weekly CSV/0.3.0'
            $request.Timeout = 15000
            $request.ReadWriteTimeout = 15000
            $response = $request.GetResponse()
            try {
                if ($CsvName -and $response.ContentType -notmatch [regex]::Escape($CsvName)) { throw "网站未返回预期的 CSV（$CsvName）。" }
                $stream = $response.GetResponseStream()
                $buffer = New-Object IO.MemoryStream
                try {
                    $stream.CopyTo($buffer)
                    $bytes = $buffer.ToArray()
                } finally {
                    $buffer.Dispose()
                    $stream.Dispose()
                }
            } finally { $response.Dispose() }

            try { $text = [Text.UTF8Encoding]::new($false, $true).GetString($bytes) }
            catch { $text = [Text.Encoding]::GetEncoding(932).GetString($bytes) }
            return $text.TrimStart([char]0xFEFF)
        } catch {
            if ($attempt -eq 2) { throw "读取赛事数据失败：$url。$($_.Exception.Message)" }
            Start-Sleep -Seconds ($attempt + 1)
        }
    }
}

function ConvertFrom-RaceCsv([string]$text, [string[]]$raceFields) {
    $reader = [IO.StringReader]::new($text)
    $parser = [Microsoft.VisualBasic.FileIO.TextFieldParser]::new($reader)
    $parser.SetDelimiters(',')
    $parser.TrimWhiteSpace = $false
    $nameIndex=[Array]::IndexOf($raceFields,'馬名')
    try {
        $header = $parser.ReadFields()
        if (($header -join ',') -cne ($raceFields -join ',')) { throw '赛事 CSV 表头有变化。' }
        while (!$parser.EndOfData) {
            $values = $parser.ReadFields()
            if ($values.Count -ne $raceFields.Count -or $values[0] -notmatch '^\d{4}-\d{2}-\d{2}$' -or
                $values[2] -notmatch '^(?:[1-9]|1[0-2])$' -or !$values[1] -or !$values[$nameIndex]) {
                throw '赛事 CSV 含不完整记录，未替换已有文件。'
            }
            $row = [ordered]@{}
            for ($i = 0; $i -lt $raceFields.Count; $i++) { $row[$raceFields[$i]] = $values[$i] }
            [pscustomobject]$row
        }
    } finally {
        $parser.Dispose()
        $reader.Dispose()
    }
}

function Get-RaceSnapshot([string]$mode, [switch]$Refresh) {
    $report=$reportModes[$mode]
    $raceCache=Join-Path $PSScriptRoot $report.Cache
    if (!$Refresh -and (Test-Path -LiteralPath $raceCache)) {
        try {
            $file = Get-Item -LiteralPath $raceCache
            if ($file.LastWriteTimeUtc -gt [datetime]::UtcNow.AddMinutes(-10)) {
                $rows = @(ConvertFrom-RaceCsv (Get-Content -LiteralPath $raceCache -Encoding UTF8 -Raw) $report.Fields)
                if ($rows.Count -or $mode -ne 'deba') { return @{ Rows = $rows; Cached = $true } }
            }
        } catch {
            # A damaged cache can be replaced by a validated download.
        }
    }
    $text = Get-JraText (Get-RaceBulkUrl $mode) -CsvName $report.CsvName
    $rows = @(ConvertFrom-RaceCsv $text $report.Fields)
    if (!$rows.Count -and $mode -eq 'deba') { throw '批量出马表为空，无法确认本期结果。' }
    $temp = Join-Path $PSScriptRoot ([guid]::NewGuid().ToString() + '.tmp')
    try {
        [IO.File]::WriteAllText($temp,$text,[Text.UTF8Encoding]::new($true))
        if ([IO.File]::Exists($raceCache)) { [IO.File]::Replace($temp,$raceCache,[NullString]::Value) }
        else { [IO.File]::Move($temp,$raceCache) }
    } finally { [IO.File]::Delete($temp) }
    return @{ Rows = $rows; Cached = $false }
}

function Get-RaceDirectory {
    $page = Get-JraText $jraBase
    $directory = @{}
    foreach ($dayBlock in ($page -split '<div class="race_date">')) {
        $header = [regex]::Match($dayBlock,'<h2>(\d+)月(\d+)日')
        if (!$header.Success) { continue }
        $day = '{0:D2}-{1:D2}' -f [int]$header.Groups[1].Value,[int]$header.Groups[2].Value
        foreach ($placeBlock in ($dayBlock -split '<div class="race_place">')) {
            $venue = [regex]::Match($placeBlock,'(?is)<h3>(.*?)</h3>')
            if (!$venue.Success) { continue }
        $place = ConvertFrom-HtmlFragment $venue.Groups[1].Value
            foreach ($link in [regex]::Matches($placeBlock,'href="(race_detail\.php\?c=\d{8}(\d{2}))"')) {
                $key = "$day|$place|$([int]$link.Groups[2].Value)"
                $directory[$key] = $jraBase + $link.Groups[1].Value
            }
        }
    }
    if (!$directory.Count) { throw '网站首页没有可识别的本期赛事目录。' }
    return $directory
}

function Get-RaceKey($row) {
    "$($row.'レース日'.Substring(5))|$($row.'競馬場')|$([int]$row.'レース番号')"
}

function Get-RaceHorseIds([string]$url) {
    $page = Get-JraText $url
    $ids = [Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    foreach ($row in [regex]::Matches($page,'(?is)<tr\b[^>]*class="(?:even_row|odd_row)"[^>]*>(.*?)</tr>')) {
        $link = [regex]::Match($row.Groups[1].Value,'(?is)href="https://db\.netkeiba\.com/horse/([0-9a-z]{10})/"[^>]*>(.*?)</a>')
        if (!$link.Success) { continue }
        $name = ConvertFrom-HtmlFragment $link.Groups[2].Value
        if (!$ids.ContainsKey($name)) { $ids[$name] = [Collections.Generic.HashSet[string]]::new() }
        [void]$ids[$name].Add($link.Groups[1].Value)
    }
    if (!$ids.Count) { throw "赛事详情页没有可核对的 netkeiba 马匹链接：$url" }
    return ,$ids
}

function Get-ListedHorseKey($row) {
    "$($row.'レース日'.Substring(2,2))|$([int]$row.'レース日'.Substring(8,2))|$($row.'競馬場')|$([int]$row.'レース番号')|$($row.'馬名')"
}

function Get-ListedHorseIndex([string]$mode, [string]$url, [hashtable]$raceMap) {
    $page=Get-JraText $url
    $index=[Collections.Generic.Dictionary[string,object]]::new([StringComparer]::Ordinal)
    $file=[regex]::Escape($reportModes[$mode].RaceLink)
    foreach ($row in [regex]::Matches($page,'(?is)<tr\b[^>]*class="(?:even_row|odd_row)"[^>]*>(.*?)</tr>')) {
        $date=[regex]::Match($row.Groups[1].Value,'^\s*<td[^>]*>\s*(\d{1,2})日')
        $race=[regex]::Match($row.Groups[1].Value,"(?is)href=""$file\?c=((\d{2})\d{8})""[^>]*>([^<]+?)(\d{1,2})R</a>")
        $horse=[regex]::Match($row.Groups[1].Value,'(?is)href="https://db\.netkeiba\.com/horse/([0-9a-z]{10})/"[^>]*>(.*?)</a>')
        if (!$date.Success -or !$race.Success -or !$horse.Success) { continue }
        $venue=ConvertFrom-HtmlFragment $race.Groups[3].Value
        $name=ConvertFrom-HtmlFragment $horse.Groups[2].Value
        $raceKey="$($race.Groups[2].Value)|$([int]$date.Groups[1].Value)|$venue|$([int]$race.Groups[4].Value)"
        if ($null -ne $raceMap) { $raceMap[$raceKey] = "$($reportModes[$mode].RaceLink)?c=$($race.Groups[1].Value)" }
        $key="$raceKey|$name"
        if (!$index.ContainsKey($key)) { $index[$key]=[Collections.Generic.HashSet[string]]::new() }
        [void]$index[$key].Add($horse.Groups[1].Value)
    }
    if (!$index.Count) { throw "赛事列表没有可核对的 netkeiba 马匹链接：$url" }
    return ,$index
}

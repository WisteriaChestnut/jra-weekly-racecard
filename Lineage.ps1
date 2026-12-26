$lineageCache = Join-Path $PSScriptRoot 'netkeiba-cache'

function Get-NetkeibaPage($url) {
    $curl = Get-Command curl.exe -ErrorAction Stop
    $temp = [IO.Path]::GetTempFileName()
    try {
        $info = New-Object Diagnostics.ProcessStartInfo
        $info.FileName = $curl.Source
        $info.Arguments = '-fsSL --retry 2 --max-time 15 -w "%{http_code}" -A "Mozilla/5.0" -o "' + $temp + '" "' + $url + '"'
        $info.UseShellExecute = $false
        $info.CreateNoWindow = $true
        $info.RedirectStandardOutput = $true
        $process = [Diagnostics.Process]::Start($info)
        try {
            $httpStatus = $process.StandardOutput.ReadToEnd().Trim()
            $process.WaitForExit()
            if ($process.ExitCode -ne 0) {
                $reason = if ($httpStatus -match '^[45]\d{2}$') { "HTTP $httpStatus" } else { "curl 退出码 $($process.ExitCode)" }
                throw "无法读取 netkeiba（$reason）：$url"
            }
        } finally { $process.Dispose() }
        $page = [IO.File]::ReadAllBytes($temp)
        try { return [Text.UTF8Encoding]::new($false,$true).GetString($page) }
        catch { return [Text.Encoding]::GetEncoding(51932).GetString($page) }
    } finally { [IO.File]::Delete($temp) }
}

function Find-LineageRoot($inputName) {
    if ($inputName -match '^https://db\.netkeiba\.com/horse/([0-9a-z]{10})/?$') {
        $id = $Matches[1]
        $url = "https://db.netkeiba.com/horse/$id/"
        $page = Get-NetkeibaPage $url
        $mare = Read-NetkeibaMareProfile $page
        if (!$mare -or $mare.Id -cne $id) { throw "此链接未能确认为牝马档案：$inputName" }
        return $mare
    }
    $word = [Uri]::EscapeDataString($inputName)
    $page = Get-NetkeibaPage "https://db.netkeiba.com/horse/list.html?word=$word"
    # An exact search can redirect to the horse profile instead of returning a results table.
    $profile = [regex]::Match($page,'(?is)<link\s+rel="canonical"\s+href="https://db\.netkeiba\.com/horse/([0-9a-z]{10})/"')
    if ($profile.Success) {
        $mare = Read-NetkeibaMareProfile $page
        if ($mare -and $mare.Name -ceq $inputName) { return $mare }
        throw "netkeiba 返回的档案未能确认为「$inputName」的牝马。请改填正确的牝马档案链接。"
    }
    $matchesById = @{}
    foreach ($row in [regex]::Matches($page,'(?is)<tr\b[^>]*>(.*?)</tr>')) {
        $cells = [regex]::Matches($row.Groups[1].Value,'(?is)<td\b[^>]*>(.*?)</td>')
        if ($cells.Count -lt 4) { continue }
        $link = [regex]::Match($cells[1].Value,'(?is)href="(?:https://db\.netkeiba\.com)?/horse/([0-9a-z]{10})/"[^>]*>(.*?)</a>')
        if ($link.Success -and (ConvertFrom-HtmlFragment $link.Groups[2].Value) -ceq $inputName -and
            (ConvertFrom-HtmlFragment $cells[2].Groups[1].Value) -ceq '牝') {
            $matchesById[$link.Groups[1].Value] = $inputName
        }
    }
    if ($matchesById.Count -gt 1) { throw "netkeiba 找到多匹名为「$inputName」的牝马。请填写所需马匹的档案链接。" }
    if (!$matchesById.Count) { throw "netkeiba 搜索结果中未找到名为「$inputName」的牝马。请检查日文名或填写该牝马的档案链接。" }
    return [pscustomobject]@{ Name = $inputName; Id = @($matchesById.Keys)[0] }
}

function Read-NetkeibaMareProfile($page) {
    $profile = [regex]::Match($page,'(?is)<link\s+rel="canonical"\s+href="https://db\.netkeiba\.com/horse/([0-9a-z]{10})/"')
    $heading = [regex]::Match($page,'(?is)<div\s+class="horse_title">\s*<h1[^>]*>(.*?)</h1>(?:(?!</div>).)*?<p\s+class="txt_01">\s*(.*?)</p>')
    $details = ConvertFrom-HtmlFragment $heading.Groups[2].Value
    if ($profile.Success -and $heading.Success -and $details -match '(?:^|\s)牝(?:\d|\s|$)') {
        return [pscustomobject]@{ Name = ConvertFrom-HtmlFragment $heading.Groups[1].Value; Id = $profile.Groups[1].Value }
    }
}

function Get-Progeny($mare) {
    $file = Join-Path $lineageCache ($mare.Id + '.json')
    if ((Test-Path -LiteralPath $file) -and (Get-Item -LiteralPath $file).LastWriteTime -gt (Get-Date).AddDays(-6)) {
        return (Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json).Children
    }
    $url = "https://db.netkeiba.com/horse/mare/$($mare.Id)/"
    $page = Get-NetkeibaPage $url
    $title = ConvertFrom-HtmlFragment ([regex]::Match($page,'(?is)<title[^>]*>(.*?)</title>').Groups[1].Value)
    if (!$title.StartsWith($mare.Name + 'の産駒成績') -or $page -notmatch '産駒成績') {
        throw "无法确认产驹页对应「$($mare.Name)」：$url"
    }
    $table = [regex]::Match($page,'(?is)<h2>産駒一覧</h2>\s*</div>\s*<table\b[^>]*>(.*?)</table>')
    if (!$table.Success -or $table.Groups[1].Value -notmatch '年度.*?</th>\s*<th[^>]*>馬名') {
        throw "无法定位产驹列表：$url"
    }
    $children = @(foreach ($row in [regex]::Matches($table.Groups[1].Value,'(?is)<tr\b[^>]*>(.*?)</tr>')) {
        $cells = [regex]::Matches($row.Groups[1].Value,'(?is)<td\b[^>]*>(.*?)</td>')
        if ($cells.Count -lt 4) { continue }
        $year = ConvertFrom-HtmlFragment $cells[0].Groups[1].Value
        if ($year -notmatch '^\d{4}$') { continue }
        $link = [regex]::Match($cells[1].Value,'(?is)href="(?:https://db\.netkeiba\.com)?/horse/([0-9a-z]{10})/"[^>]*>(.*?)</a>')
        if (!$link.Success) { throw "产驹记录缺少马匹链接：$url" }
        [pscustomobject]@{
            Id = $link.Groups[1].Value
            Name = ConvertFrom-HtmlFragment $link.Groups[2].Value
            Year = [int]$year
            Sex = ConvertFrom-HtmlFragment $cells[2].Groups[1].Value
        }
    })
    $null = [IO.Directory]::CreateDirectory($lineageCache)
    $temp = Join-Path $lineageCache ([guid]::NewGuid().ToString() + '.tmp')
    try {
        @{ Children = $children } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $temp -Encoding UTF8
        if ([IO.File]::Exists($file)) { [IO.File]::Replace($temp, $file, [NullString]::Value) }
        else { [IO.File]::Move($temp, $file) }
    } finally { [IO.File]::Delete($temp) }
    return $children
}

function Get-LineageCandidates($inputs, [Collections.Generic.List[string]]$failures) {
    $latestRunnerYear = [TimeZoneInfo]::ConvertTimeBySystemTimeZoneId([datetime]::UtcNow,'Tokyo Standard Time').Year - 2
    foreach ($inputName in $inputs) {
        try { $root = Find-LineageRoot $inputName }
        catch {
            $failures.Add("始祖「$inputName」未能确认：$($_.Exception.Message)")
            continue
        }
        $queue = [Collections.Generic.Queue[object]]::new()
        $seen = [Collections.Generic.HashSet[string]]::new()
        [void]$seen.Add($root.Id)
        $queue.Enqueue(@{ Horse = $root; Chain = @($root.Name); Depth = 0 })
        while ($queue.Count) {
            $parent = $queue.Dequeue()
            Set-RunStage "正在读取牝系分支：$($parent.Horse.Name)…"
            try { $children = @(Get-Progeny $parent.Horse) }
            catch {
                $failures.Add("始祖 $($root.Name) / 分支 $($parent.Horse.Name)：$($_.Exception.Message)")
                continue
            }
            foreach ($child in $children) {
                if (!$seen.Add($child.Id)) { continue }
                $chain = @($child.Name) + $parent.Chain
                $depth = $parent.Depth + 1
                if ($child.Year -le $latestRunnerYear -and $child.Name -notmatch 'の\d{4}$') {
                    [pscustomobject]@{
                        Id = $child.Id
                        Name = $child.Name
                        Mother = $parent.Horse.Name
                        Root = $root.Name
                        Depth = $depth
                        Chain = $chain -join ' → '
                        Source = "https://db.netkeiba.com/horse/mare/$($parent.Horse.Id)/"
                    }
                }
                if ($child.Sex -eq '牝' -and $child.Year -le ($latestRunnerYear - 2)) {
                    $queue.Enqueue(@{ Horse = $child; Chain = $chain; Depth = $depth })
                }
            }
        }
    }
}

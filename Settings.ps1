$configPath = Join-Path $PSScriptRoot 'settings.json'
$logPath = Join-Path $PSScriptRoot 'last-run.txt'
$logFolder = Join-Path $PSScriptRoot 'logs'
$taskName = 'JRA出马表-' + [Environment]::UserName
$dayNames = @('星期日','星期一','星期二','星期三','星期四','星期五','星期六')
$searchLabels = [ordered]@{
    father_name = '父名'; jockey_name = '骑师'; horse_name = '马名'; bms_name = '母父名'
    stable = '练马师'; owner_name = '马主'; farm_name = '生产者'; color = '毛色'
}
$hitColumns = [ordered]@{
    father_name = '命中父'; bms_name = '命中母父'; owner_name = '命中马主'; farm_name = '命中生产者'
    jockey_name = '命中骑师'; horse_name = '命中马名'; stable = '命中练马师'; color = '命中毛色'
}
$lineageColumns = @('命中牝系始祖','相隔代数','母链','血统来源链接')
$coatColors = @('鹿毛','黒鹿毛','青鹿毛','青毛','栗毛','栃栗毛','芦毛','白毛')

function Read-Settings {
    if (Test-Path -LiteralPath $configPath) {
        return Get-Content -LiteralPath $configPath -Raw -Encoding UTF8 | ConvertFrom-Json
    }
    return (New-DefaultSettings)
}

function New-DefaultSettings {
    return [pscustomobject]@{
        Horses = "ベンバトル|ゴールドシップ|ダノンバラード|ロージズインメイ|ジョーカプチーノ|ウインブライト|ダノンザキッド|ローレルリバー|ウインカーネリアン|アイルハヴアナザー|コンデュイット|ダノンシャンティ".Split('|')
        Organizations = @('サラブレッドクラブ・ラフィアン','ブルースターズファーム','ビッグレッドファーム')
        LineageRoots = @()
        Folder = Join-Path $PSScriptRoot 'CSV'
        OutputMode = 'deba'
        Day = 5
        Time = '19:00'
    }
}

function Clean-Names($names) {
    $names | ForEach-Object { ([string]$_).Trim() } | Where-Object { $_ } | Select-Object -Unique
}

function ConvertFrom-HtmlFragment($markup) {
    return ([Net.WebUtility]::HtmlDecode(($markup -replace '<[^>]+>',' ')) -replace '\s+',' ').Trim()
}

function Get-SearchSettings($settings) {
    $searches = @{}
    foreach ($role in $searchLabels.Keys) {
        $names = if ($settings.Searches) { $settings.Searches.$role }
            elseif ($role -in @('father_name','bms_name')) { $settings.Horses }
            elseif ($role -in @('owner_name','farm_name')) { $settings.Organizations }
        $searches[$role] = @(Clean-Names $names)
    }
    return $searches
}

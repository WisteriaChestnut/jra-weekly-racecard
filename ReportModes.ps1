$reportColumnNames = @{
    レース日='比赛日期'; 競馬場='赛马场'; レース番号='场次'; レース名='比赛名称'; 距離='距离米'
    枠番='枠号'; 馬番='马号'; 馬名='马名'; 馬齢='性别年龄'; 騎手='骑师'; 厩舎='练马师'
    父名='父'; 母名='母'; 母父名='母父'; 着順='名次'; 人気='人气排名'; タイム='完赛时间'
    馬主名='马主'; 生産者名='生产者'
}
$commonBulkFields = @{ horse_name='馬名'; stable='厩舎' }
$reportModes = [ordered]@{
    deba = @{
        Label='出马表'; CsvName='jra_syutuba.csv'; Cache='racecard-cache.csv'
        Fields='レース日 競馬場 レース番号 レース名 距離 枠番 馬番 馬名 馬齢 騎手 厩舎 父名 母名 母父名'.Split()
        BulkFields=$commonBulkFields + @{ father_name='父名'; bms_name='母父名'; jockey_name='騎手' }
        SourceRoles=@('owner_name','farm_name','color')
        RaceLink='race_detail.php'
    }
    result = @{
        Label='结果表'; CsvName='jra_result.csv'; Cache='racecard-cache-result.csv'
        Fields='レース日 競馬場 レース番号 レース名 距離 枠番 馬番 馬名 馬齢 着順 人気 タイム 騎手 厩舎 父名 母名 母父名'.Split()
        BulkFields=$commonBulkFields + @{ jockey_name='騎手' }
        SourceRoles=@('father_name','bms_name','owner_name','farm_name','color')
        RaceLink='race_result.php'
    }
    g = @{
        Label='特别登录表'; CsvName='jra_regist.csv'; Cache='racecard-cache-g.csv'
        Fields='レース日 競馬場 レース番号 レース名 距離 馬名 馬齢 厩舎 父名 母名 母父名'.Split()
        BulkFields=$commonBulkFields + @{ father_name='父名'; bms_name='母父名' }
        SourceRoles=@('owner_name','farm_name','color')
        RaceLink='race_regist.php'
    }
}

function Get-SelectedMode($settings) {
    if ((Get-SelectedCircuit $settings) -eq 'NAR' -and $settings.OutputMode -eq 'g') { return 'deba' }
    if ($settings.OutputMode -and $reportModes.Contains([string]$settings.OutputMode)) {
        return [string]$settings.OutputMode
    }
    return 'deba'
}

function Get-SelectedCircuit($settings) {
    if ($settings.Circuit -eq 'NAR') { return 'NAR' }
    return 'JRA'
}

function Get-EffectiveSearchRoles($searches, [string]$mode, [string]$circuit='JRA') {
    $excluded=if ($circuit -eq 'NAR') { 'color' } else { 'mother_name' }
    $searchLabels.Keys | Where-Object { $_ -ne $excluded -and $searches[$_].Count -and !($mode -eq 'g' -and $_ -eq 'jockey_name') }
}

function Get-ReportFolder([string]$root,[string]$label,[string]$circuit) {
    if ($circuit -eq 'NAR') { $root=Join-Path $root 'NAR' }
    return (Join-Path $root $label)
}

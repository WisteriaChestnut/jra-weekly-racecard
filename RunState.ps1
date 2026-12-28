function Test-RunCancellation {
    if ($CancelPath -and (Test-Path -LiteralPath $CancelPath)) {
        throw [OperationCanceledException]::new('查询已取消。')
    }
}

function Set-RunStage([string]$stage) {
    Test-RunCancellation
    if ($ProgressPath) { [IO.File]::WriteAllText($ProgressPath,$stage,[Text.UTF8Encoding]::new($true)) }
}

function New-RunReportPath {
    $folder = [IO.Directory]::CreateDirectory($logFolder).FullName
    $stamp = Get-Date -Format 'yyyy-MM-dd_HHmmss_fff'
    $id = [guid]::NewGuid().ToString('N').Substring(0,8)
    return (Join-Path $folder "JRA_${stamp}_$id.log")
}

function Write-RunReport([string]$message, [string]$reportPath) {
    if (!$reportPath) { $reportPath = New-RunReportPath }
    $entry = "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $message" + [Environment]::NewLine
    $encoding = [Text.UTF8Encoding]::new($true)
    [IO.File]::WriteAllText($reportPath,$entry,$encoding)
    $temp = $reportPath + '.latest.tmp'
    try {
        [IO.File]::WriteAllText($temp,$entry,$encoding)
        if ([IO.File]::Exists($logPath)) { [IO.File]::Replace($temp,$logPath,[NullString]::Value) }
        else { [IO.File]::Move($temp,$logPath) }
    } catch {
        [Console]::Error.WriteLine("无法更新最近一次日志：$($_.Exception.Message)")
    } finally { [IO.File]::Delete($temp) }
}

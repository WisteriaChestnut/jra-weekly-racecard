function Test-RunCancellation {
    if ($CancelPath -and (Test-Path -LiteralPath $CancelPath)) {
        throw [OperationCanceledException]::new('查询已取消。')
    }
}

function Set-RunStage([string]$stage) {
    Test-RunCancellation
    if ($ProgressPath) { [IO.File]::WriteAllText($ProgressPath,$stage,[Text.UTF8Encoding]::new($true)) }
}

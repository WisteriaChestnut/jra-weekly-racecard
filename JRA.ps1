param([switch]$Fetch, [switch]$RefreshRaceCache, [string]$ProgressPath, [string]$CancelPath, [string]$ValidateInput)
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
$launcherPath = $PSCommandPath
foreach ($module in @('Settings.ps1','RunState.ps1','Lineage.ps1','Bulk.ps1','Export.ps1','Search.ps1')) {
    . (Join-Path $PSScriptRoot $module)
}

if ($ValidateInput) {
    $results = @(foreach ($name in @(Get-Content -LiteralPath $ValidateInput -Encoding UTF8)) {
        try {
            $root = Find-LineageRoot $name
            [pscustomobject]@{ Input = $name; Name = $root.Name; Id = $root.Id; Error = '' }
        } catch { [pscustomobject]@{ Input = $name; Name = ''; Id = ''; Error = $_.Exception.Message } }
    })
    ConvertTo-Json -InputObject $results | Set-Content -LiteralPath "$ValidateInput.json" -Encoding UTF8
    exit 0
}

if ($Fetch) {
    try {
        $result = Fetch-Csv (Read-Settings) -RefreshRaceCache:$RefreshRaceCache
        "$(Get-Date -Format 'yyyy-MM-dd HH:mm') $result" | Set-Content -LiteralPath $logPath -Encoding UTF8
    } catch {
        if ($_.Exception -is [OperationCanceledException]) {
            "$(Get-Date -Format 'yyyy-MM-dd HH:mm') 已取消，本次未写入出马表。" | Set-Content -LiteralPath $logPath -Encoding UTF8
            exit 2
        }
        "$(Get-Date -Format 'yyyy-MM-dd HH:mm') 获取失败：$($_.Exception.Message)" | Set-Content -LiteralPath $logPath -Encoding UTF8
        [Console]::Error.WriteLine($_.ScriptStackTrace)
        exit 1
    }
    exit 0
}

. (Join-Path $PSScriptRoot 'Desktop.ps1')

param(
    [switch]$Fetch, [switch]$RefreshRaceCache, [string]$ProgressPath, [string]$CancelPath,
    [string]$ValidateInput, [string]$SettingsInput, [string]$RunReportPath, [string]$PreviewResultPath
)
$ErrorActionPreference = 'Stop'
Set-Location -LiteralPath $PSScriptRoot
$launcherPath = $PSCommandPath
foreach ($module in @('Settings.ps1','ReportModes.ps1','RunState.ps1','Lineage.ps1','Bulk.ps1','RaceMetadata.ps1','Export.ps1','Search.ps1','Nar.ps1')) {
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
    $exitCode = 0
    try {
        $prefs = if ($SettingsInput) { Get-Content -LiteralPath $SettingsInput -Raw -Encoding UTF8 | ConvertFrom-Json } else { Read-Settings }
        $output = Fetch-Csv $prefs -RefreshRaceCache:$RefreshRaceCache
        $result = $output.Message
    } catch {
        if ($_.Exception -is [OperationCanceledException]) {
            $exitCode = 2
            $result = '已取消，本次未写入 CSV。'
        } else {
            $exitCode = 1
            $result = "获取失败：$($_.Exception.Message)"
            [Console]::Error.WriteLine($_.ScriptStackTrace)
        }
    }
    Write-RunReport $result $RunReportPath
    if (!$exitCode -and $PreviewResultPath) {
        $output | ConvertTo-Json -Compress | Set-Content -LiteralPath $PreviewResultPath -Encoding UTF8
    }
    exit $exitCode
}

. (Join-Path $PSScriptRoot 'Theme.ps1')
. (Join-Path $PSScriptRoot 'PreviewImage.ps1')
. (Join-Path $PSScriptRoot 'Preview.ps1')
. (Join-Path $PSScriptRoot 'Desktop.ps1')

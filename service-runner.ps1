$ErrorActionPreference = 'Stop'
$env:MEDIATION_PREFIX = 'http://127.0.0.1:8765/'
$env:MEDIATION_SERVICE_MODE = '1'

$secretDirectory = Join-Path $env:ProgramData 'DiscuProMediation'
$logPath = Join-Path $secretDirectory 'service.log'
if ((Test-Path -LiteralPath $logPath -PathType Leaf) -and (Get-Item -LiteralPath $logPath).Length -gt 1048576) {
    Move-Item -LiteralPath $logPath -Destination ($logPath + '.old') -Force
}

try {
    & (Join-Path $PSScriptRoot 'server.ps1') *>> $logPath
}
catch {
    $message = '{0} Service stopped: {1}' -f [DateTime]::Now.ToString('o'), $_.Exception.Message
    [System.IO.File]::AppendAllText($logPath, $message + [Environment]::NewLine, [System.Text.Encoding]::UTF8)
    exit 1
}

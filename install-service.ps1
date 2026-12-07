$ErrorActionPreference = 'Stop'

$identity = [System.Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object -TypeName System.Security.Principal.WindowsPrincipal -ArgumentList $identity
if (-not $principal.IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Run this script from an elevated Windows PowerShell session.'
}

$root = $PSScriptRoot
$secureAppPassword = Read-Host -Prompt 'Enter the current mediation web password (12+ characters; enter a new one to change it)' -AsSecureString
if (-not $secureAppPassword -or $secureAppPassword.Length -lt 12) {
    if ($secureAppPassword) {
        $secureAppPassword.Dispose()
    }
    throw 'The web password must be at least 12 characters. No task was installed.'
}

$appPasswordPointer = [IntPtr]::Zero
$secretDirectory = Join-Path $env:ProgramData 'DiscuProMediation'
$logPath = Join-Path $secretDirectory 'service.log'
$entropy = [System.Text.Encoding]::UTF8.GetBytes('DiscuPro|LocalMachine|v1')

try {
    $appPasswordPointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secureAppPassword)
    $appPasswordText = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($appPasswordPointer)
    $appPasswordBytes = [System.Text.Encoding]::UTF8.GetBytes($appPasswordText)

    Add-Type -AssemblyName System.Security
    $protectedAppPassword = [System.Security.Cryptography.ProtectedData]::Protect(
        $appPasswordBytes,
        $entropy,
        [System.Security.Cryptography.DataProtectionScope]::LocalMachine
    )

    if (-not (Test-Path -LiteralPath $secretDirectory -PathType Container)) {
        New-Item -ItemType Directory -Path $secretDirectory -Force | Out-Null
    }
    if ((Get-Item -LiteralPath $secretDirectory -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) {
        throw 'The service secrets directory cannot be a reparse point.'
    }

    $directoryAcl = New-Object System.Security.AccessControl.DirectorySecurity
    $directoryAcl.SetAccessRuleProtection($true, $false)
    $directoryAcl.SetOwner((New-Object -TypeName System.Security.Principal.NTAccount -ArgumentList 'BUILTIN\Administrators'))
    foreach ($account in @('NT AUTHORITY\SYSTEM', 'BUILTIN\Administrators')) {
        $rule = [System.Security.AccessControl.FileSystemAccessRule]::new(
            $account,
            [System.Security.AccessControl.FileSystemRights]::FullControl,
            [System.Security.AccessControl.InheritanceFlags]'ContainerInherit, ObjectInherit',
            [System.Security.AccessControl.PropagationFlags]::None,
            [System.Security.AccessControl.AccessControlType]::Allow
        )
        $directoryAcl.AddAccessRule($rule)
    }
    Set-Acl -LiteralPath $secretDirectory -AclObject $directoryAcl

    $passwordTarget = Join-Path $secretDirectory 'app-password.dpapi'
    [System.IO.File]::WriteAllBytes($passwordTarget, $protectedAppPassword)

    $urlAcl = & netsh.exe http show urlacl url=http://127.0.0.1:8765/ 2>&1
    $reservationText = $urlAcl -join "`n"
    $needsUrlReservation = $true
    if ($LASTEXITCODE -eq 0 -and $reservationText -match 'NT AUTHORITY\\SYSTEM') {
        $needsUrlReservation = $false
    }
    elseif ($LASTEXITCODE -eq 0 -and $reservationText -match 'Reserved URL') {
        throw '127.0.0.1:8765 is already reserved for another account. No URL ACL was changed.'
    }
    if ($needsUrlReservation) {
        & netsh.exe http add urlacl url=http://127.0.0.1:8765/ 'user=NT AUTHORITY\SYSTEM' | Out-Null
        if ($LASTEXITCODE -ne 0) {
            throw 'Could not reserve the loopback listener for SYSTEM. No task was installed.'
        }
    }

    $powerShellPath = Join-Path $PSHOME 'powershell.exe'
    $runnerPath = Join-Path $root 'service-runner.ps1'
    $action = New-ScheduledTaskAction -Execute $powerShellPath -Argument (
        '-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File "{0}"' -f $runnerPath
    ) -WorkingDirectory $root
    $trigger = New-ScheduledTaskTrigger -AtStartup -RandomDelay (New-TimeSpan -Seconds 30)
    $principal = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
    $settings = New-ScheduledTaskSettingsSet `
        -StartWhenAvailable `
        -ExecutionTimeLimit ([TimeSpan]::Zero) `
        -RestartCount 999 `
        -RestartInterval (New-TimeSpan -Minutes 1) `
        -MultipleInstances IgnoreNew `
        -AllowStartIfOnBatteries `
        -DontStopIfGoingOnBatteries
    $task = New-ScheduledTask `
        -Action $action `
        -Trigger $trigger `
        -Principal $principal `
        -Settings $settings `
        -Description 'Runs the DiscuPro mediation web application at system startup.'
    Register-ScheduledTask -TaskName 'DiscuProMediation' -InputObject $task -Force | Out-Null
    Start-ScheduledTask -TaskName 'DiscuProMediation'

    $ready = $false
    for ($attempt = 0; $attempt -lt 30; $attempt++) {
        try {
            $response = Invoke-WebRequest -Uri 'http://127.0.0.1:8765/' -UseBasicParsing -TimeoutSec 2
            if ($response.StatusCode -eq 200) {
                $ready = $true
                break
            }
        }
        catch {
            Start-Sleep -Seconds 1
        }
    }
    if (-not $ready) {
        throw "The task was created, but the app did not become ready. Check DiscuProMediation and $logPath."
    }

    Write-Host 'DiscuProMediation was installed and started; the local health check passed.'
    Write-Host 'The task runs as SYSTEM at startup. Nginx proxies HTTPS requests to the loopback listener.'
    Write-Host 'URL: https://bwdl.duckdns.org/mediation/'
    Write-Host "Log: $logPath"
}
finally {
    if ($appPasswordPointer -ne [IntPtr]::Zero) {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($appPasswordPointer)
    }
    if ($secureAppPassword) {
        $secureAppPassword.Dispose()
    }
    if ($appPasswordBytes) {
        [Array]::Clear($appPasswordBytes, 0, $appPasswordBytes.Length)
    }
    if ($protectedAppPassword) {
        [Array]::Clear($protectedAppPassword, 0, $protectedAppPassword.Length)
    }
    if ($entropy) {
        [Array]::Clear($entropy, 0, $entropy.Length)
    }
    $appPasswordText = $null
}

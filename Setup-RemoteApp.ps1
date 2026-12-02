#Requires -Version 5.1
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [Parameter(Position = 0)]
    [string[]]$Apps,

    [string]$ServerAddress = $env:COMPUTERNAME,

    [string]$UserGroup,

    [string]$AllowedUser = "$env:USERDOMAIN\$env:USERNAME",

    [string]$OutputDir = (Join-Path $PSScriptRoot 'rdp'),

    [ValidateSet('Auto', 'Server', 'Client')]
    [string]$Mode = 'Auto',

    [ValidateSet('Configure', 'EnableRdp', 'OpenFirewall')]
    [string]$Action = 'Configure',

    [string]$CollectionName = 'RemoteApps',

    [switch]$NoHostConfig,

    [switch]$AllowBlankPassword,

    [switch]$Force
)

$ErrorActionPreference = 'Stop'

function Test-Admin {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Write-RdpFile {
    param([string]$Path, [string[]]$Lines)
    $parent = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $parent)) {
        New-Item -ItemType Directory -Path $parent -Force | Out-Null
    }
    [IO.File]::WriteAllLines($Path, $Lines, [Text.Encoding]::ASCII)
}

$osInfo = Get-CimInstance -ClassName Win32_OperatingSystem
$editionId = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -Name EditionID -ErrorAction SilentlyContinue).EditionID
$isServerOs = $osInfo.ProductType -ne 1

$hostKind = switch ($Mode) {
    'Server' { 'Server' }
    'Client' { 'Client' }
    default { if ($isServerOs) { 'Server' } else { 'Client' } }
}

if ($hostKind -eq 'Client' -and $editionId -match 'Home') {
    throw "Windows Home non puo' ospitare sessioni Remote Desktop. Serve Windows Pro/Enterprise o Windows Server."
}

$rdpUsersGroup = $null
if (-not $UserGroup) {
    $rdpUsersGroup = Get-LocalGroup -SID 'S-1-5-32-555' -ErrorAction SilentlyContinue
    if ($rdpUsersGroup) {
        $UserGroup = "$env:COMPUTERNAME\$($rdpUsersGroup.Name)"
    }
}

if ($Action -eq 'EnableRdp') {
    Write-Host "Abilitazione Desktop remoto su $($env:COMPUTERNAME)" -ForegroundColor Cyan
    if (-not (Test-Admin)) { throw 'Esegui PowerShell come amministratore.' }

    if ($PSCmdlet.ShouldProcess($env:COMPUTERNAME, 'Abilitazione Desktop remoto')) {
        Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server' -Name fDenyTSConnections -Value 0
        Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp' -Name UserAuthentication -Value 1
        Get-NetFirewallRule -Group '@FirewallAPI.dll,-28752' -ErrorAction SilentlyContinue | Enable-NetFirewallRule
        Write-Host 'RDP abilitato: fDenyTSConnections=0, NLA attivo, regole firewall predefinite attive.'

        if ($rdpUsersGroup -and $AllowedUser) {
            $member = Get-LocalGroupMember -Group $rdpUsersGroup -ErrorAction SilentlyContinue | Where-Object { $_.Name -eq $AllowedUser }
            if (-not $member) {
                Add-LocalGroupMember -Group $rdpUsersGroup -Member $AllowedUser
                Write-Host "Utente aggiunto a '$($rdpUsersGroup.Name)': $AllowedUser"
            } else {
                Write-Host "Utente gia' presente in '$($rdpUsersGroup.Name)': $AllowedUser"
            }
        }
    }
    return
}

if ($Action -eq 'OpenFirewall') {
    Write-Host 'Apertura regola firewall RDP (TCP 3389)' -ForegroundColor Cyan
    if (-not (Test-Admin)) { throw 'Esegui PowerShell come amministratore.' }

    if ($PSCmdlet.ShouldProcess($env:COMPUTERNAME, 'Apertura regola firewall RDP')) {
        Get-NetFirewallRule -Group '@FirewallAPI.dll,-28752' -ErrorAction SilentlyContinue | Enable-NetFirewallRule

        $ruleName = 'RemoteApp RDP (TCP 3389)'
        $existing = Get-NetFirewallRule -DisplayName $ruleName -ErrorAction SilentlyContinue
        if ($existing) {
            $existing | Enable-NetFirewallRule
            Write-Host "Regola gia' presente, abilitata: $ruleName"
        } else {
            New-NetFirewallRule -DisplayName $ruleName -Direction Inbound -Action Allow -Protocol TCP -LocalPort 3389 `
                -Profile Any -Description 'Consente RDP e RemoteApp (TCP 3389)' | Out-Null
            Write-Host "Regola creata e abilitata: $ruleName (TCP 3389, tutti i profili)"
        }
        Write-Host 'Attenzione: 3389 aperto su tutti i profili. Usare solo su rete fidata o via VPN.' -ForegroundColor Yellow
    }
    return
}

if (-not $Apps -or $Apps.Count -eq 0) {
    throw 'Nessuna applicazione specificata: usa -Apps (oppure -Action EnableRdp / OpenFirewall).'
}

$appList = New-Object System.Collections.Generic.List[object]
$seenAliases = @{}

foreach ($spec in $Apps) {
    $parts = $spec -split '=', 2
    if ($parts.Count -eq 2) {
        $name = $parts[0].Trim()
        $candidate = $parts[1].Trim()
    } else {
        $candidate = $spec.Trim()
        $name = [IO.Path]::GetFileNameWithoutExtension($candidate)
    }

    if (-not (Test-Path -LiteralPath $candidate -PathType Leaf)) {
        Write-Warning "Percorso non trovato, app ignorata: $candidate"
        continue
    }

    $fullPath = (Resolve-Path -LiteralPath $candidate).Path
    $alias = $name -replace '[^A-Za-z0-9]', ''
    if ([string]::IsNullOrEmpty($alias)) { $alias = 'App' }

    $unique = $alias
    $suffix = 2
    while ($seenAliases.ContainsKey($unique)) {
        $unique = "$alias$suffix"
        $suffix++
    }
    $seenAliases[$unique] = $true

    $appList.Add([pscustomobject]@{
        Name    = $name
        Path    = $fullPath
        Alias   = $unique
    })
}

if ($appList.Count -eq 0) {
    throw 'Nessuna applicazione valida: controlla i percorsi passati con -Apps.'
}

if ($hostKind -eq 'Server' -and -not $UserGroup) {
    throw 'Gruppo utenti non determinato: specifica -UserGroup (es. DOMINIO\GRUPPO-RDP).'
}

if ($hostKind -eq 'Server') {
    Write-Host "Modalita' RemoteApp (RDS) su Windows Server - host: $ServerAddress" -ForegroundColor Cyan

    if (-not (Test-Admin)) { throw 'Esegui PowerShell come amministratore.' }
    if (-not (Get-Command Install-WindowsFeature -ErrorAction SilentlyContinue)) {
        throw 'Modulo ServerManager non trovato: esegui lo script su Windows Server.'
    }

    $roleNames = @('RDS-RD-Server', 'RDS-Connection-Broker', 'RDS-Web-Access')
    $missing = @(Get-WindowsFeature -Name $roleNames | Where-Object { -not $_.Installed } | Select-Object -ExpandProperty Name)

    if ($missing.Count -gt 0) {
        if (-not $PSCmdlet.ShouldProcess($env:COMPUTERNAME, "Installazione ruoli: $($missing -join ', ')")) { return }
        $result = Install-WindowsFeature -Name $roleNames -IncludeManagementTools
        Write-Host 'Ruoli RDS installati.'
        if ($result.RestartNeeded -ne 'No') {
            Write-Host 'Riavvia il server e riesegui lo script: la configurazione riprendera'' da qui.' -ForegroundColor Yellow
            return
        }
    }

    if ($AllowBlankPassword -and $PSCmdlet.ShouldProcess($env:COMPUTERNAME, 'Accesso RDP senza password')) {
        Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa' -Name LimitBlankPasswordUse -Value 0 -Type DWord -Force
        Write-Host 'LimitBlankPasswordUse = 0: accesso di rete/RDP consentito anche a utenti senza password.' -ForegroundColor Yellow
    }

    Import-Module RemoteDesktop -ErrorAction Stop

    if (-not (Get-RDServer -ErrorAction SilentlyContinue)) {
        if ($PSCmdlet.ShouldProcess($ServerAddress, 'Deployment RDS (broker + session host + web access)')) {
            New-RDSessionDeployment -ConnectionBroker $ServerAddress -SessionHost $ServerAddress -WebAccessServer $ServerAddress | Out-Null
            Write-Host 'Deployment RDS creato.'
        }
    }

    if (-not (Get-RDSessionCollection -CollectionName $CollectionName -ErrorAction SilentlyContinue)) {
        if ($PSCmdlet.ShouldProcess($CollectionName, 'Creazione raccolta sessioni')) {
            New-RDSessionCollection -CollectionName $CollectionName -SessionHost $ServerAddress -ConnectionBroker $ServerAddress `
                -UserGroup $UserGroup -CollectionDescription 'RemoteApp pubblicate via PowerShell' | Out-Null
            Write-Host "Raccolta '$CollectionName' creata (accesso: $UserGroup)."
        }
    } else {
        Write-Host "Raccolta '$CollectionName' gia' presente."
    }

    foreach ($app in $appList) {
        $existing = Get-RDRemoteApp -CollectionName $CollectionName -Alias $app.Alias -ErrorAction SilentlyContinue
        if ($existing) {
            if ($Force) {
                if ($PSCmdlet.ShouldProcess($app.Name, 'Aggiornamento RemoteApp')) {
                    Set-RDRemoteApp -CollectionName $CollectionName -Alias $app.Alias -DisplayName $app.Name `
                        -FilePath $app.Path -CommandLineSetting DoNotAllow -ShowInWebAccess $false | Out-Null
                    Write-Host "  Aggiornata: $($app.Name)"
                }
            } else {
                Write-Host "  Gia' pubblicata: $($app.Name) (usa -Force per aggiornarla)"
            }
        } elseif ($PSCmdlet.ShouldProcess($app.Name, 'Pubblicazione RemoteApp')) {
            New-RDRemoteApp -CollectionName $CollectionName -Alias $app.Alias -DisplayName $app.Name `
                -FilePath $app.Path -CommandLineSetting DoNotAllow -ShowInWebAccess $false | Out-Null
            Write-Host "  Pubblicata: $($app.Name) [$($app.Alias)]"
        }
    }

    foreach ($app in $appList) {
        $lines = @(
            "full address:s:$ServerAddress"
            "loadbalanceinfo:s:tsv://MS Terminal Services Plugin.1.$CollectionName"
            'remoteapplicationmode:i:1'
            "remoteapplicationprogram:s:||$($app.Alias)"
            "remoteapplicationname:s:$($app.Name)"
            "alternate shell:s:||$($app.Alias)"
            'shell working directory:s:'
            'disableremoteappcapscheck:i:1'
            'prompt for credentials:i:1'
            'authentication level:i:2'
            'enablecredsspsupport:i:1'
            'redirectclipboard:i:1'
            'redirectprinters:i:1'
            'redirectsmartcards:i:1'
            'audiomode:i:0'
            'use redirection server name:i:0'
        )
        $rdpPath = Join-Path $OutputDir ("{0}.rdp" -f $app.Name)
        if ($PSCmdlet.ShouldProcess($rdpPath, 'Generazione file .rdp')) {
            Write-RdpFile -Path $rdpPath -Lines $lines
            Write-Host "  RDP: $rdpPath"
        }
    }

    Write-Host ''
    Write-Host "Fatto. Copia i .rdp su un altro PC e aprili con mstsc." -ForegroundColor Green
    Write-Host 'Requisiti: server in dominio AD, utenti nel gruppo di accesso, licenze RDS CAL (tolleranza 120 giorni).'
    Write-Host 'Da Internet esponi 3389 solo tramite VPN/firewall: RDP pubblico non e'' sicuro.'
    return
}

Write-Host "Windows ${editionId}: configuro RemoteApp su Windows client tramite TsAppAllowList." -ForegroundColor Cyan
Write-Host 'Vincolo: una sola sessione utente per volta.'

$allowListKey = 'HKLM:\Software\Microsoft\Windows NT\CurrentVersion\Terminal Server\TsAppAllowList'

if (-not $NoHostConfig) {
    if (-not (Test-Admin)) {
        throw 'Per configurare RemoteApp e Desktop remoto esegui come amministratore (oppure usa -NoHostConfig per generare solo i file .rdp).'
    }

    if ($PSCmdlet.ShouldProcess($env:COMPUTERNAME, 'Abilitazione Desktop remoto (RDP + NLA + firewall)')) {
        Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server' -Name fDenyTSConnections -Value 0
        Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp' -Name UserAuthentication -Value 1
        Get-NetFirewallRule -Group '@FirewallAPI.dll,-28752' -ErrorAction SilentlyContinue | Enable-NetFirewallRule
        Write-Host 'Desktop remoto abilitato: NLA attivo, regole firewall abilitate.'
    }

    if ($AllowBlankPassword -and $PSCmdlet.ShouldProcess($env:COMPUTERNAME, 'Accesso RDP senza password')) {
        Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa' -Name LimitBlankPasswordUse -Value 0 -Type DWord -Force
        Write-Host 'LimitBlankPasswordUse = 0: accesso di rete/RDP consentito anche a utenti senza password.' -ForegroundColor Yellow
    }

    if ($PSCmdlet.ShouldProcess($allowListKey, 'Abilitazione elenco app RemoteApp')) {
        if (-not (Test-Path -LiteralPath $allowListKey)) {
            New-Item -Path $allowListKey -Force | Out-Null
        }
        Set-ItemProperty -Path $allowListKey -Name fDisabledAllowList -Value 1 -Type DWord -Force
        Write-Host 'TsAppAllowList: fDisabledAllowList = 1'
    }

    $appsRoot = Join-Path $allowListKey 'Applications'
    if ($PSCmdlet.ShouldProcess($appsRoot, 'Registrazione applicazioni RemoteApp')) {
        if (-not (Test-Path -LiteralPath $appsRoot)) {
            New-Item -Path $appsRoot -Force | Out-Null
        }
        foreach ($app in $appList) {
            $appKey = Join-Path $appsRoot $app.Alias
            if (-not (Test-Path -LiteralPath $appKey)) {
                New-Item -Path $appKey -Force | Out-Null
            }
            Set-ItemProperty -Path $appKey -Name 'Name' -Value $app.Alias -Type String -Force
            Set-ItemProperty -Path $appKey -Name 'Path' -Value $app.Path -Type String -Force
            Write-Host "  Registrata: $($app.Name) -> Name=$($app.Alias) Path=$($app.Path)"
        }
    }

    if ($PSCmdlet.ShouldProcess($AllowedUser, "Aggiunta a $UserGroup")) {
        if (-not $rdpUsersGroup) {
            $rdpUsersGroup = Get-LocalGroup -Name $UserGroup -ErrorAction SilentlyContinue
            if (-not $rdpUsersGroup -and $UserGroup -match '^[^\\]+\\(.+)$') {
                $rdpUsersGroup = Get-LocalGroup -Name $Matches[1] -ErrorAction SilentlyContinue
            }
        }
        if (-not $rdpUsersGroup) {
            Write-Warning "Gruppo '$UserGroup' non trovato: aggiungi manualmente '$AllowedUser' al gruppo Desktop remoto."
        } else {
            $member = Get-LocalGroupMember -Group $rdpUsersGroup -ErrorAction SilentlyContinue | Where-Object { $_.Name -eq $AllowedUser }
            if (-not $member) {
                Add-LocalGroupMember -Group $rdpUsersGroup -Member $AllowedUser
                Write-Host "Utente aggiunto a '$($rdpUsersGroup.Name)': $AllowedUser"
            } else {
                Write-Host "Utente gia' presente in '$($rdpUsersGroup.Name)': $AllowedUser"
            }
        }
    }
}

foreach ($app in $appList) {
    $lines = @(
        "full address:s:$ServerAddress"
        'prompt for credentials:i:1'
        'authentication level:i:2'
        'enablecredsspsupport:i:1'
        'screen mode id:i:2'
        'use multimon:i:0'
        'redirectclipboard:i:1'
        'redirectprinters:i:1'
        'redirectsmartcards:i:1'
        'audiomode:i:0'
        'remoteapplicationmode:i:1'
        "remoteapplicationname:s:$($app.Name)"
        "remoteapplicationprogram:s:$($app.Alias)"
        'remoteapplicationcmdline:s:'
    )
    $rdpPath = Join-Path $OutputDir ("{0}.rdp" -f $app.Name)
    if ($PSCmdlet.ShouldProcess($rdpPath, 'Generazione .rdp RemoteApp')) {
        Write-RdpFile -Path $rdpPath -Lines $lines
        Write-Host "  RDP: $rdpPath"
    }
}

Write-Host ''
Write-Host "Fatto. File .rdp in: $OutputDir" -ForegroundColor Green
Write-Host 'Sul PC client apri il .rdp con mstsc: parte solo la finestra dell''app, senza desktop.'
Write-Host 'Il nome in remoteapplicationprogram deve corrispondere al valore Name in TsAppAllowList\Applications.'

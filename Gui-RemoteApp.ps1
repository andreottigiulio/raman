#Requires -Version 5.1

if ([Threading.Thread]::CurrentThread.GetApartmentState() -ne [Threading.ApartmentState]::STA) {
    Start-Process powershell.exe -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-Sta', '-File', "`"$PSCommandPath`"")
    exit
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
[void][System.Windows.Forms.Application]::EnableVisualStyles()

$script:setupScript = Join-Path $PSScriptRoot 'Setup-RemoteApp.ps1'

function Test-Admin {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Show-Error([string]$Message) {
    [void][System.Windows.Forms.MessageBox]::Show($Message, 'RemoteApp Setup', 'OK', 'Error')
}

function Show-Info([string]$Message) {
    [void][System.Windows.Forms.MessageBox]::Show($Message, 'RemoteApp Setup', 'OK', 'Information')
}

function Append-Log([string]$Text) {
    $script:txtLog.AppendText($Text + [Environment]::NewLine)
    $script:txtLog.SelectionStart = $script:txtLog.TextLength
    $script:txtLog.ScrollToCaret()
}

function Set-ControlsEnabled([bool]$Enabled) {
    $controls = @(
        $txtName, $txtPath, $btnBrowse, $btnAdd, $btnRemove, $btnClear, $lvApps,
        $cmbServer, $btnDetect, $txtGroup, $txtUser, $chkBlank, $cmbMode, $txtOut, $btnOut,
        $chkForce, $chkConfig, $btnRun, $btnEnableRdp, $btnFirewall
    )
    foreach ($c in $controls) { $c.Enabled = $Enabled }
    if ($btnElevate.Visible) { $btnElevate.Enabled = $Enabled }
}

if (-not (Test-Path -LiteralPath $script:setupScript)) {
    Show-Error "Script non trovato:`r`n$script:setupScript`r`n`r`nTieni Gui-RemoteApp.ps1 nella stessa cartella di Setup-RemoteApp.ps1."
    exit
}

$form = New-Object System.Windows.Forms.Form
$form.Text = 'RemoteApp / Desktop remoto - Configuratore'
$form.ClientSize = New-Object System.Drawing.Size(840, 760)
$form.FormBorderStyle = 'FixedSingle'
$form.MaximizeBox = $false
$form.StartPosition = 'CenterScreen'
$form.Font = New-Object System.Drawing.Font('Segoe UI', 9)

$grpApps = New-Object System.Windows.Forms.GroupBox
$grpApps.Text = 'Applicazioni da pubblicare'
$grpApps.Location = New-Object System.Drawing.Point(12, 10)
$grpApps.Size = New-Object System.Drawing.Size(816, 250)
$form.Controls.Add($grpApps)

$lblName = New-Object System.Windows.Forms.Label
$lblName.Text = 'Nome'
$lblName.Location = New-Object System.Drawing.Point(14, 28)
$lblName.AutoSize = $true
$grpApps.Controls.Add($lblName)

$script:txtName = New-Object System.Windows.Forms.TextBox
$script:txtName.Location = New-Object System.Drawing.Point(70, 25)
$script:txtName.Size = New-Object System.Drawing.Size(190, 23)
$grpApps.Controls.Add($script:txtName)

$lblPath = New-Object System.Windows.Forms.Label
$lblPath.Text = 'Percorso'
$lblPath.Location = New-Object System.Drawing.Point(272, 28)
$lblPath.AutoSize = $true
$grpApps.Controls.Add($lblPath)

$txtPath = New-Object System.Windows.Forms.TextBox
$txtPath.Location = New-Object System.Drawing.Point(330, 25)
$txtPath.Size = New-Object System.Drawing.Size(305, 23)
$grpApps.Controls.Add($txtPath)

$btnBrowse = New-Object System.Windows.Forms.Button
$btnBrowse.Text = 'Sfoglia...'
$btnBrowse.Location = New-Object System.Drawing.Point(641, 24)
$btnBrowse.Size = New-Object System.Drawing.Size(85, 26)
$grpApps.Controls.Add($btnBrowse)

$btnAdd = New-Object System.Windows.Forms.Button
$btnAdd.Text = 'Aggiungi'
$btnAdd.Location = New-Object System.Drawing.Point(732, 24)
$btnAdd.Size = New-Object System.Drawing.Size(72, 26)
$grpApps.Controls.Add($btnAdd)

$lvApps = New-Object System.Windows.Forms.ListView
$lvApps.Location = New-Object System.Drawing.Point(14, 60)
$lvApps.Size = New-Object System.Drawing.Size(702, 176)
$lvApps.View = 'Details'
$lvApps.FullRowSelect = $true
$lvApps.MultiSelect = $true
$lvApps.GridLines = $true
$lvApps.HideSelection = $false
[void]$lvApps.Columns.Add('Nome', 180)
[void]$lvApps.Columns.Add('Percorso', 515)
$grpApps.Controls.Add($lvApps)

$btnRemove = New-Object System.Windows.Forms.Button
$btnRemove.Text = 'Rimuovi'
$btnRemove.Location = New-Object System.Drawing.Point(724, 60)
$btnRemove.Size = New-Object System.Drawing.Size(80, 26)
$grpApps.Controls.Add($btnRemove)

$btnClear = New-Object System.Windows.Forms.Button
$btnClear.Text = 'Svuota'
$btnClear.Location = New-Object System.Drawing.Point(724, 92)
$btnClear.Size = New-Object System.Drawing.Size(80, 26)
$grpApps.Controls.Add($btnClear)

$grpHost = New-Object System.Windows.Forms.GroupBox
$grpHost.Text = 'Host e accesso'
$grpHost.Location = New-Object System.Drawing.Point(12, 268)
$grpHost.Size = New-Object System.Drawing.Size(500, 152)
$form.Controls.Add($grpHost)

$lblServer = New-Object System.Windows.Forms.Label
$lblServer.Text = 'Host / IP'
$lblServer.Location = New-Object System.Drawing.Point(14, 28)
$lblServer.AutoSize = $true
$grpHost.Controls.Add($lblServer)

$cmbServer = New-Object System.Windows.Forms.ComboBox
$cmbServer.Location = New-Object System.Drawing.Point(130, 25)
$cmbServer.Size = New-Object System.Drawing.Size(240, 23)
$cmbServer.DropDownStyle = 'DropDown'
$cmbServer.Text = $env:COMPUTERNAME
$grpHost.Controls.Add($cmbServer)

$btnDetect = New-Object System.Windows.Forms.Button
$btnDetect.Text = 'Rileva IP'
$btnDetect.Location = New-Object System.Drawing.Point(376, 24)
$btnDetect.Size = New-Object System.Drawing.Size(90, 26)
$grpHost.Controls.Add($btnDetect)

$lblGroup = New-Object System.Windows.Forms.Label
$lblGroup.Text = 'Gruppo utenti'
$lblGroup.Location = New-Object System.Drawing.Point(14, 60)
$lblGroup.AutoSize = $true
$grpHost.Controls.Add($lblGroup)

$txtGroup = New-Object System.Windows.Forms.TextBox
$txtGroup.Location = New-Object System.Drawing.Point(130, 57)
$txtGroup.Size = New-Object System.Drawing.Size(240, 23)
$grpHost.Controls.Add($txtGroup)

$lblUser = New-Object System.Windows.Forms.Label
$lblUser.Text = 'Utente autorizzato'
$lblUser.Location = New-Object System.Drawing.Point(14, 92)
$lblUser.AutoSize = $true
$grpHost.Controls.Add($lblUser)

$txtUser = New-Object System.Windows.Forms.TextBox
$txtUser.Location = New-Object System.Drawing.Point(130, 89)
$txtUser.Size = New-Object System.Drawing.Size(240, 23)
$txtUser.Text = "$env:USERDOMAIN\$env:USERNAME"
$grpHost.Controls.Add($txtUser)

$chkBlank = New-Object System.Windows.Forms.CheckBox
$chkBlank.Text = 'Consenti accesso senza password'
$chkBlank.Location = New-Object System.Drawing.Point(14, 118)
$chkBlank.AutoSize = $true
$grpHost.Controls.Add($chkBlank)

$grpOptions = New-Object System.Windows.Forms.GroupBox
$grpOptions.Text = 'Modalita' + [char]0x00E0 + ' e output'
$grpOptions.Location = New-Object System.Drawing.Point(524, 268)
$grpOptions.Size = New-Object System.Drawing.Size(304, 152)
$form.Controls.Add($grpOptions)

$lblMode = New-Object System.Windows.Forms.Label
$lblMode.Text = 'Modalita'
$lblMode.Location = New-Object System.Drawing.Point(14, 28)
$lblMode.AutoSize = $true
$grpOptions.Controls.Add($lblMode)

$cmbMode = New-Object System.Windows.Forms.ComboBox
$cmbMode.Location = New-Object System.Drawing.Point(86, 25)
$cmbMode.Size = New-Object System.Drawing.Size(200, 23)
$cmbMode.DropDownStyle = 'DropDownList'
[void]$cmbMode.Items.Add('Auto (rileva il sistema)')
[void]$cmbMode.Items.Add('Windows Server (RemoteApp RDS)')
[void]$cmbMode.Items.Add('Windows client (RemoteApp)')
$cmbMode.SelectedIndex = 0
$grpOptions.Controls.Add($cmbMode)

$lblOut = New-Object System.Windows.Forms.Label
$lblOut.Text = 'Cartella output'
$lblOut.Location = New-Object System.Drawing.Point(14, 60)
$lblOut.AutoSize = $true
$grpOptions.Controls.Add($lblOut)

$txtOut = New-Object System.Windows.Forms.TextBox
$txtOut.Location = New-Object System.Drawing.Point(86, 57)
$txtOut.Size = New-Object System.Drawing.Size(130, 23)
$txtOut.Text = Join-Path $PSScriptRoot 'rdp'
$grpOptions.Controls.Add($txtOut)

$btnOut = New-Object System.Windows.Forms.Button
$btnOut.Text = 'Salva...'
$btnOut.Location = New-Object System.Drawing.Point(220, 56)
$btnOut.Size = New-Object System.Drawing.Size(66, 26)
$grpOptions.Controls.Add($btnOut)

$chkForce = New-Object System.Windows.Forms.CheckBox
$chkForce.Text = 'Aggiorna app esistenti'
$chkForce.Location = New-Object System.Drawing.Point(14, 86)
$chkForce.AutoSize = $true
$grpOptions.Controls.Add($chkForce)

$chkConfig = New-Object System.Windows.Forms.CheckBox
$chkConfig.Text = 'Configura host (RDP / ruoli RDS)'
$chkConfig.Location = New-Object System.Drawing.Point(14, 108)
$chkConfig.AutoSize = $true
$chkConfig.Checked = $true
$grpOptions.Controls.Add($chkConfig)

$toolTip = New-Object System.Windows.Forms.ToolTip
$toolTip.SetToolTip($cmbServer, 'Nome host o IP con cui il client raggiunge la macchina, anche con porta (es. 192.168.0.100:3389 o 127.0.0.1:13389). Se QEMU usa la rete NAT non usare l''IP interno della VM.')
$toolTip.SetToolTip($btnDetect, 'Ricarica nome host e indirizzi IPv4 locali (esclusi loopback e link-local).')
$toolTip.SetToolTip($btnOut, 'Apre la finestra Salva con nome: scegli la cartella di destinazione, anche di rete. Il nome file indica solo la cartella; i .rdp mantengono il nome dell''app.')
$toolTip.SetToolTip($txtGroup, 'Gruppo autorizzato ad accedere. Vuoto = gruppo locale Utenti desktop remoto.')
$toolTip.SetToolTip($txtUser, 'Utente aggiunto al gruppo Desktop remoto (solo modalita client).')
$toolTip.SetToolTip($chkBlank, 'Imposta LimitBlankPasswordUse=0 per consentire RDP a utenti senza password. Riduce la sicurezza: usare solo su rete fidata.')
$toolTip.SetToolTip($chkConfig, 'Se disattivato genera solo i file .rdp senza modificare il sistema.')

$btnRun = New-Object System.Windows.Forms.Button
$btnRun.Text = 'Configura host e genera i file .rdp'
$btnRun.Location = New-Object System.Drawing.Point(12, 428)
$btnRun.Size = New-Object System.Drawing.Size(816, 36)
$form.Controls.Add($btnRun)

$btnEnableRdp = New-Object System.Windows.Forms.Button
$btnEnableRdp.Text = 'Abilita RDP'
$btnEnableRdp.Location = New-Object System.Drawing.Point(12, 472)
$btnEnableRdp.Size = New-Object System.Drawing.Size(140, 28)
$form.Controls.Add($btnEnableRdp)

$btnFirewall = New-Object System.Windows.Forms.Button
$btnFirewall.Text = 'Apri firewall'
$btnFirewall.Location = New-Object System.Drawing.Point(160, 472)
$btnFirewall.Size = New-Object System.Drawing.Size(140, 28)
$form.Controls.Add($btnFirewall)

$btnOpen = New-Object System.Windows.Forms.Button
$btnOpen.Text = 'Apri cartella RDP'
$btnOpen.Location = New-Object System.Drawing.Point(308, 472)
$btnOpen.Size = New-Object System.Drawing.Size(160, 28)
$form.Controls.Add($btnOpen)

$btnElevate = New-Object System.Windows.Forms.Button
$btnElevate.Text = 'Riavvia come amministratore'
$btnElevate.Location = New-Object System.Drawing.Point(486, 472)
$btnElevate.Size = New-Object System.Drawing.Size(210, 28)
$btnElevate.Visible = -not (Test-Admin)
$form.Controls.Add($btnElevate)

$toolTip.SetToolTip($btnEnableRdp, 'Abilita Desktop remoto (fDenyTSConnections=0, NLA, firewall) e aggiunge l''utente autorizzato al gruppo.')
$toolTip.SetToolTip($btnFirewall, 'Abilita le regole RDP predefinite e crea una regola inbound TCP 3389 se assente.')

$lblStatus = New-Object System.Windows.Forms.Label
$lblStatus.Location = New-Object System.Drawing.Point(12, 508)
$lblStatus.Size = New-Object System.Drawing.Size(816, 20)
$lblStatus.Text = if (Test-Admin) { 'Pronto.' } else { 'Non amministratore: eleva per configurare l''host.' }
$form.Controls.Add($lblStatus)

$grpLog = New-Object System.Windows.Forms.GroupBox
$grpLog.Text = 'Log'
$grpLog.Location = New-Object System.Drawing.Point(12, 536)
$grpLog.Size = New-Object System.Drawing.Size(816, 214)
$form.Controls.Add($grpLog)

$script:txtLog = New-Object System.Windows.Forms.TextBox
$script:txtLog.Multiline = $true
$script:txtLog.ReadOnly = $true
$script:txtLog.ScrollBars = 'Both'
$script:txtLog.WordWrap = $false
$script:txtLog.Dock = 'Fill'
$script:txtLog.BackColor = [System.Drawing.Color]::White
$script:txtLog.Font = New-Object System.Drawing.Font('Consolas', 8.5)
$grpLog.Controls.Add($script:txtLog)

$btnBrowse.Add_Click({
    $dlg = New-Object System.Windows.Forms.OpenFileDialog
    $dlg.Filter = 'Eseguibili (*.exe;*.bat;*.cmd)|*.exe;*.bat;*.cmd|Tutti i file (*.*)|*.*'
    $dlg.Title = 'Seleziona il programma da pubblicare'
    if ($dlg.ShowDialog() -eq 'OK') {
        $txtPath.Text = $dlg.FileName
        if ([string]::IsNullOrWhiteSpace($txtName.Text)) {
            $txtName.Text = [IO.Path]::GetFileNameWithoutExtension($dlg.FileName)
        }
    }
})

$btnAdd.Add_Click({
    $path = $txtPath.Text.Trim().Trim('"')
    $name = $txtName.Text.Trim()
    if ([string]::IsNullOrWhiteSpace($path)) { Show-Error 'Indica il percorso del programma.'; return }
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { Show-Error "File non trovato:`r`n$path"; return }
    $full = (Resolve-Path -LiteralPath $path).Path
    if ([string]::IsNullOrWhiteSpace($name)) { $name = [IO.Path]::GetFileNameWithoutExtension($full) }
    if ($name.Contains('=')) { Show-Error "Il nome non puo' contenere '='."; return }
    foreach ($item in $lvApps.Items) {
        if ($item.Text -eq $name -and $item.SubItems[1].Text -eq $full) {
            Show-Info 'Applicazione gia'' presente nell''elenco.'
            return
        }
    }
    $row = New-Object System.Windows.Forms.ListViewItem($name)
    [void]$row.SubItems.Add($full)
    [void]$lvApps.Items.Add($row)
    $txtName.Text = ''
    $txtPath.Text = ''
})

$btnRemove.Add_Click({
    foreach ($item in @($lvApps.SelectedItems)) { $lvApps.Items.Remove($item) }
})

$btnClear.Add_Click({ $lvApps.Items.Clear() })

$btnOut.Add_Click({
    $dlg = New-Object System.Windows.Forms.SaveFileDialog
    $dlg.Title = 'Scegli la cartella di output (Salva con nome)'
    $dlg.Filter = 'File RDP (*.rdp)|*.rdp|Tutti i file (*.*)|*.*'
    $dlg.DefaultExt = 'rdp'
    $dlg.AddExtension = $true
    $dlg.OverwritePrompt = $false
    $dlg.CheckPathExists = $true
    $dlg.RestoreDirectory = $true

    $defaultName = 'RemoteApp.rdp'
    if ($lvApps.Items.Count -gt 0) {
        $safe = ($lvApps.Items[0].Text -replace '[\\/:*?"<>|]', '').Trim()
        if ($safe) { $defaultName = "$safe.rdp" }
    }
    $dlg.FileName = $defaultName

    $currentDir = $txtOut.Text.Trim()
    if ($currentDir -and (Test-Path -LiteralPath $currentDir -PathType Container)) {
        $dlg.InitialDirectory = $currentDir
    }

    if ($dlg.ShowDialog() -eq 'OK') {
        $chosen = $dlg.FileName.Trim()
        if (Test-Path -LiteralPath $chosen -PathType Container) {
            $txtOut.Text = $chosen
        } else {
            $dir = Split-Path -Parent $chosen
            if ($dir) { $txtOut.Text = $dir }
        }
    }
})

$btnOpen.Add_Click({
    $dir = $txtOut.Text.Trim()
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    Start-Process explorer.exe -ArgumentList "`"$dir`""
})

$btnElevate.Add_Click({
    try {
        Start-Process powershell.exe -Verb RunAs -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-Sta', '-File', "`"$PSCommandPath`"")
        $form.Close()
    } catch {
        Show-Error 'Elevazione annullata o non riuscita.'
    }
})

function Update-ServerAddresses {
    $current = $cmbServer.Text
    $cmbServer.Items.Clear()
    [void]$cmbServer.Items.Add($env:COMPUTERNAME)
    try {
        Get-NetIPAddress -AddressFamily IPv4 -ErrorAction Stop |
            Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' } |
            Sort-Object -Property IPAddress |
            ForEach-Object { [void]$cmbServer.Items.Add($_.IPAddress) }
    } catch { }
    if ([string]::IsNullOrWhiteSpace($current)) { $current = $env:COMPUTERNAME }
    $cmbServer.Text = $current
}

$btnDetect.Add_Click({ Update-ServerAddresses })

$btnEnableRdp.Add_Click({
    if (-not (Test-Admin)) { Show-Error "Serve l'amministratore per abilitare Desktop remoto: usa 'Riavvia come amministratore'."; return }
    $extra = @{ AllowedUser = $txtUser.Text.Trim() }
    if (-not [string]::IsNullOrWhiteSpace($txtGroup.Text)) { $extra['UserGroup'] = $txtGroup.Text.Trim() }
    Start-Action 'EnableRdp' $extra
})

$btnFirewall.Add_Click({
    if (-not (Test-Admin)) { Show-Error "Serve l'amministratore per aprire la regola firewall: usa 'Riavvia come amministratore'."; return }
    Start-Action 'OpenFirewall' @{}
})

function Start-Action {
    param([string]$ActionName, [hashtable]$Extra)

    $setupParams = @{ Action = $ActionName }
    if ($Extra) { foreach ($key in $Extra.Keys) { $setupParams[$key] = $Extra[$key] } }

    Append-Log ''
    Append-Log "Azione: $ActionName"
    Start-Setup -SetupParams $setupParams
}

function Start-Setup {
    param([hashtable]$SetupParams)

    $script:queue = New-Object 'System.Collections.Concurrent.ConcurrentQueue[string]'
    $script:ps = [PowerShell]::Create()
    [void]$script:ps.AddScript({
        param($ScriptPath, $SetupParams, $Queue)
        & $ScriptPath @SetupParams *>&1 | ForEach-Object {
            $text = ($_ | Out-String).TrimEnd()
            if ($text) { $Queue.Enqueue($text) }
        }
    })
    [void]$script:ps.AddArgument($script:setupScript)
    [void]$script:ps.AddArgument($SetupParams)
    [void]$script:ps.AddArgument($script:queue)

    Append-Log ''
    Append-Log "=== Avvio $(Get-Date -Format 'HH:mm:ss') ==="
    $lblStatus.Text = 'Configurazione in corso...'
    Set-ControlsEnabled $false

    try {
        $script:handle = $script:ps.BeginInvoke()
    } catch {
        Append-Log "ERRORE avvio: $($_.Exception.Message)"
        $lblStatus.Text = 'Errore di avvio.'
        $script:ps.Dispose()
        Set-ControlsEnabled $true
        return
    }
    $script:timer.Start()
}

$script:timer = New-Object System.Windows.Forms.Timer
$script:timer.Interval = 250
$script:timer.Add_Tick({
    $line = ''
    while ($script:queue.TryDequeue([ref]$line)) { Append-Log $line }

    if (-not $script:handle.IsCompleted) { return }
    $script:timer.Stop()

    $failed = $false
    try {
        [void]$script:ps.EndInvoke($script:handle)
    } catch {
        $failed = $true
        Append-Log "ERRORE: $($_.Exception.Message)"
    }
    foreach ($e in $script:ps.Streams.Error) {
        $failed = $true
        Append-Log "ERRORE: $e"
    }
    while ($script:queue.TryDequeue([ref]$line)) { Append-Log $line }

    $script:ps.Dispose()
    $script:handle = $null
    Set-ControlsEnabled $true
    Append-Log "=== Fine $(Get-Date -Format 'HH:mm:ss') ==="
    $lblStatus.Text = if ($failed) { 'Terminato con errori: controlla il log.' } else { 'Completato.' }
})

$btnRun.Add_Click({
    if ($lvApps.Items.Count -eq 0) { Show-Error 'Aggiungi almeno un''applicazione.'; return }
    if ([string]::IsNullOrWhiteSpace($cmbServer.Text)) { Show-Error 'Scegli o digita l''indirizzo dell''host (nome o IP).'; return }
    if ([string]::IsNullOrWhiteSpace($txtOut.Text)) { Show-Error 'Indica la cartella di output.'; return }
    if ($chkConfig.Checked -and -not (Test-Admin)) {
        Show-Error "La configurazione dell'host richiede i privilegi di amministratore.`r`nUsa 'Riavvia come amministratore' oppure togli la spunta 'Configura host'."
        return
    }

    $specs = @()
    foreach ($item in $lvApps.Items) { $specs += ('{0}={1}' -f $item.Text, $item.SubItems[1].Text) }

    $setupParams = @{
        Apps          = $specs
        ServerAddress = $cmbServer.Text.Trim()
        OutputDir     = $txtOut.Text.Trim()
        Mode          = @('Auto', 'Server', 'Client')[$cmbMode.SelectedIndex]
    }
    if (-not [string]::IsNullOrWhiteSpace($txtGroup.Text)) { $setupParams['UserGroup'] = $txtGroup.Text.Trim() }
    if (-not [string]::IsNullOrWhiteSpace($txtUser.Text)) { $setupParams['AllowedUser'] = $txtUser.Text.Trim() }
    if ($chkForce.Checked) { $setupParams['Force'] = $true }
    if ($chkBlank.Checked) { $setupParams['AllowBlankPassword'] = $true }
    if (-not $chkConfig.Checked) { $setupParams['NoHostConfig'] = $true }

    Append-Log ('Apps:   ' + ($specs -join ' | '))
    Append-Log ('Host:   ' + $setupParams.ServerAddress)
    Append-Log ('Modo:   ' + $setupParams.Mode)
    Append-Log ('Output: ' + $setupParams.OutputDir)
    Start-Setup -SetupParams $setupParams
})

$form.Add_FormClosing({
    param($sender, $e)
    if ($script:timer.Enabled) {
        [void][System.Windows.Forms.MessageBox]::Show('Configurazione in corso: attendi la fine prima di chiudere.', 'RemoteApp Setup', 'OK', 'Warning')
        $e.Cancel = $true
    }
})

Update-ServerAddresses

[void]$form.ShowDialog()
$form.Dispose()

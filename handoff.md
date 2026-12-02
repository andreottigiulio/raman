# Handoff — Raman

## Stato

- Data: 2026-12-03
- Versione: 1.0.0
- Repository: https://github.com/andreottigiulio/raman
- Release: v1.0.0 pubblicata — https://github.com/andreottigiulio/raman/releases/tag/v1.0.0
- Stato: funzionante su Windows client; GUI e CLI operative; release pubblicata con launcher autonomo.

## Obiettivo

Configurare RemoteApp su Windows per una o più applicazioni e generare i file `.rdp` da usare su un altro PC. Supporta Windows client (metodo `TsAppAllowList`) e Windows Server (RDS), con azioni per abilitare RDP, aprire il firewall e consentire utenti senza password.

## Struttura

| File | Ruolo |
| --- | --- |
| `Gui-RemoteApp.ps1` | GUI WinForms, log live, elevate UAC, azioni RDP/firewall |
| `Setup-RemoteApp.ps1` | CLI e logica di configurazione, generazione `.rdp` |
| `Raman.cmd` | Launcher autonomo: incorpora i due script in base64, li estrae in `%LOCALAPPDATA%\Raman` e avvia la GUI |
| `README.md` | Documentazione utente |
| `handoff.md` | Questo file |

## Metodo implementato

### Windows client

- Chiave: `HKLM\Software\Microsoft\Windows NT\CurrentVersion\Terminal Server\TsAppAllowList`
- `fDisabledAllowList = 1` (DWORD)
- `Applications\<alias>` con `Name` (SZ) e `Path` (SZ)
- `.rdp`: `remoteapplicationmode:i:1`, `remoteapplicationname`, `remoteapplicationprogram`, `remoteapplicationcmdline`
- Limite: una sessione utente alla volta.

### Windows Server

- Ruoli: `RDS-RD-Server`, `RDS-Connection-Broker`, `RDS-Web-Access`
- `New-RDSessionDeployment`, `New-RDSessionCollection`, `New-RDRemoteApp`
- `.rdp` con `loadbalanceinfo` e alias `||alias`.

### Host

- RDP: `fDenyTSConnections=0`, NLA `UserAuthentication=1`
- Firewall: gruppo `@FirewallAPI.dll,-28752`, regola inbound TCP 3389 opzionale
- Gruppo Desktop remoto risolto per SID `S-1-5-32-555` (locale-indipendente)
- Accesso senza password: `LimitBlankPasswordUse=0`

## Test eseguiti

- Parsing PowerShell di entrambi gli script: OK.
- Avvio GUI (smoke test): processo attivo, nessun errore.
- Generazione `.rdp` in modalità Client con app di test e IP: OK.
- Runspace in background con log live: OK.
- Guardia admin sulle azioni `EnableRdp`/`OpenFirewall`: OK.
- Dialog "Salva con nome" (`SaveFileDialog`): sintassi e avvio GUI OK; interazione manuale non automatizzata.
- `Raman.cmd`: estrazione in `%LOCALAPPDATA%\Raman`, contenuti identici agli originali e avvio GUI verificati.
- Creazione repo, push e release via API REST (token nel Credential Manager): OK; asset caricati con HTTP 201.

## Problemi noti

- **QEMU in NAT user-mode**: l'host non raggiunge la VM sull'IP interno. Gateway/DNS con MAC `52-55-c0-a8-...` indicano NAT sintetico. Serve `hostfwd` o rete bridge.
- Su Windows client RemoteApp consente una sola sessione utente per volta.
- Windows Home non supporta Remote Desktop come host.
- La modalità Server richiede dominio AD, gruppo di accesso e CAL RDS (tolleranza 120 giorni).
- `gh` CLI locale va in crash (runtime Go) in questa VM; repo e release vengono gestiti via API REST con il token nel Credential Manager.

## Prossimi passi

- Verificare la release e il download di `Raman.cmd` da un client pulito.
- Provare la connessione dall'host QEMU usando `hostfwd` e rigenerare il `.rdp` con `127.0.0.1:13389`.
- Aggiungere eventuale icona/firma al launcher `.cmd`.
- Valutare un test automatico del dialog di salvataggio.

## Changelog

### 2026-12-03 — v1.0.0

- Creati `README.md` e `handoff.md`.
- Aggiunto `Raman.cmd` autonomo con estrazione in `%LOCALAPPDATA%\Raman`.
- Pubblicati repository e release v1.0.0 con asset `Raman.cmd`, `Gui-RemoteApp.ps1`, `Setup-RemoteApp.ps1`.

### 2026-12-02

- GUI WinForms con selezione app, host/IP, gruppo, utente, modalità e output.
- Implementato RemoteApp su Windows client tramite `TsAppAllowList`.
- Aggiunte azioni `EnableRdp` e `OpenFirewall` (CLI e GUI).
- Aggiunta opzione accesso senza password.
- Sostituito il selettore cartelle con "Salva con nome" (`SaveFileDialog`), con supporto percorsi di rete.
- Diagnosticato il limite di raggiungibilità della VM QEMU in NAT.

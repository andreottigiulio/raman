# Raman — RemoteApp Manager per Windows

Raman configura **RemoteApp** su Windows e genera i file `.rdp` da aprire sul PC client. Include una GUI WinForms e una CLI PowerShell, supporta sia Windows client (10/11 Pro/Enterprise) sia Windows Server (RDS), e mette a disposizione azioni rapide per abilitare Desktop remoto e aprire il firewall.

## Funzionalità

- Pubblicazione di una o più applicazioni su Windows client tramite `TsAppAllowList` (metodo RemoteApp senza Windows Server).
- Modalità Windows Server: installazione ruoli RDS, deployment, raccolta sessioni e pubblicazione RemoteApp.
- Generazione di file `.rdp` con `remoteapplicationmode`, nome e alias dell'app.
- Host configurabile come nome, IP o `host:porta` (utile con NAT e port forwarding).
- Abilitazione Desktop remoto: `fDenyTSConnections=0`, NLA attivo, regole firewall predefinite.
- Apertura della regola firewall TCP 3389.
- Opzione accesso senza password per utenti senza password (`LimitBlankPasswordUse=0`).
- Cartella di output scelta con il classico "Salva con nome", anche su percorsi di rete/UNC.
- GUI con log live, elevazione UAC e avvio delle azioni RDP/firewall.
- Launcher singolo `Raman.cmd` che incorpora gli script e apre la GUI.

## Requisiti

- Windows 10/11 Pro o Enterprise, oppure Windows Server. Le edizioni Home non possono ospitare sessioni Remote Desktop.
- PowerShell 5.1 (incluso in Windows).
- Privilegi di amministratore per configurare l'host; la GUI offre "Riavvia come amministratore".
- Sul client serve `mstsc` (Client Desktop remoto).
- Per la modalità Server: dominio AD, utenti nel gruppo di accesso e licenze RDS CAL (tolleranza 120 giorni).

## Avvio rapido

Scarica `Raman.cmd` dalla release e avvialo: estrae gli script in `%LOCALAPPDATA%\Raman` e apre la GUI.

In alternativa, dal repository:

```powershell
powershell -Sta -ExecutionPolicy Bypass -File .\Gui-RemoteApp.ps1
```

## Uso della GUI

1. Aggiungi una o più applicazioni (nome e percorso dell'eseguibile).
2. Indica l'host raggiungibile dal client: nome, IP oppure `host:porta`.
3. Imposta gruppo utenti e utente autorizzato, se necessario.
4. Scegli la modalità (Auto, Windows Server RDS, Windows client), la cartella di output con "Salva...".
5. Premi "Configura host e genera i file .rdp".

Pulsanti aggiuntivi:

- **Abilita RDP**: attiva Desktop remoto con NLA e firewall, aggiunge l'utente al gruppo.
- **Apri firewall**: abilita le regole RDP e crea una regola inbound TCP 3389 se assente.
- **Apri cartella**: apre la cartella dei `.rdp`.
- **Riavvia come amministratore**: rilancia la GUI elevata.

Opzioni: "Aggiorna app esistenti" equivale a `-Force`; disattivando "Configura host" vengono generati solo i file `.rdp`.

## Uso della CLI

```powershell
# Windows client: pubblica due app e genera i .rdp
.\Setup-RemoteApp.ps1 -Apps "Blocco note=C:\Windows\notepad.exe","Paint=C:\Windows\System32\mspaint.exe" `
    -ServerAddress 192.168.1.50 -Mode Client -OutputDir .\rdp

# Windows Server: RemoteApp RDS
.\Setup-RemoteApp.ps1 -Apps "Blocco note=C:\Windows\notepad.exe" `
    -ServerAddress srv01 -Mode Server -UserGroup "DOMINIO\GRUPPO-RDP"

# Solo generazione .rdp, senza modificare il sistema
.\Setup-RemoteApp.ps1 -Apps "Blocco note=C:\Windows\notepad.exe" -NoHostConfig

# Azioni singole
.\Setup-RemoteApp.ps1 -Action EnableRdp
.\Setup-RemoteApp.ps1 -Action OpenFirewall
```

Le app si passano come `Nome=percorso` oppure solo `percorso` (il nome deriva dal file). Da `cmd.exe` usa `powershell -ExecutionPolicy Bypass -File Setup-RemoteApp.ps1 ...`.

### Parametri principali

| Parametro | Default | Descrizione |
| --- | --- | --- |
| `-Apps` | obbligatorio per `Configure` | Elenco `Nome=percorso` o percorsi |
| `-ServerAddress` | `$env:COMPUTERNAME` | Host/IP/`host:porta` scritto nei `.rdp` |
| `-UserGroup` | gruppo locale Desktop remoto | Gruppo autorizzato (obbligatorio su Server) |
| `-AllowedUser` | `DOMINIO\UTENTE` corrente | Utente aggiunto al gruppo |
| `-OutputDir` | `.\rdp` accanto allo script | Cartella dei `.rdp` |
| `-Mode` | `Auto` | `Auto`, `Server`, `Client` |
| `-Action` | `Configure` | `Configure`, `EnableRdp`, `OpenFirewall` |
| `-CollectionName` | `RemoteApps` | Nome raccolta RDS |
| `-NoHostConfig` | off | Genera solo i `.rdp` |
| `-AllowBlankPassword` | off | Consente accesso RDP a utenti senza password |
| `-Force` | off | Aggiorna RemoteApp già pubblicate |

## Come funziona su Windows client

Il metodo si basa sull'allow-list di Terminal Server:

- `HKLM\Software\Microsoft\Windows NT\CurrentVersion\Terminal Server\TsAppAllowList`
- `fDisabledAllowList = 1` (REG_DWORD)
- `Applications\<alias>` con `Name` (REG_SZ) e `Path` (REG_SZ)

Il `.rdp` generato contiene, tra le altre righe:

```
remoteapplicationmode:i:1
remoteapplicationname:s:<Nome>
remoteapplicationprogram:s:<alias>
remoteapplicationcmdline:s:
```

Limite noto: su Windows client è consentita **una sola sessione utente alla volta** e viene mostrata solo la finestra dell'app, non il desktop.

Riferimento del metodo: [Utilizzare le RemoteApp su Windows client](https://www.devadmin.it/2025/03/12/utilizzare-le-remoteapp-su-windows-client/).

## Sicurezza

- NLA viene attivato insieme a Desktop remoto.
- Esporre la porta 3389 su Internet non è sicuro: usare VPN o un firewall.
- L'opzione "accesso senza password" riduce la sicurezza: usarla solo su rete fidata.
- La regola firewall creata dal tool è inbound TCP 3389 su tutti i profili.

## QEMU e macchine virtuali in NAT

Se il server gira in QEMU con rete user-mode (NAT), l'IP interno della VM (ad esempio `192.168.0.100`) **non è raggiungibile dall'host**. Indizio: gateway e DNS hanno MAC sintetici tipo `52-55-c0-a8-00-01` (l'IP è codificato nel MAC).

Aggiungi un port forwarding alla netdev di QEMU:

```
-netdev user,id=net0,hostfwd=tcp:127.0.0.1:13389-:3389 -device e1000,netdev=net0
```

Poi rigenera il `.rdp` con host `127.0.0.1:13389` (raggiungibile solo dall'host) oppure `0.0.0.0:13389` e `IP-LAN-HOST:13389` per gli altri PC. In alternativa usa una rete bridge/tap, evitando conflitti con la subnet della LAN fisica.

## Struttura del progetto

| File | Descrizione |
| --- | --- |
| `Gui-RemoteApp.ps1` | GUI WinForms |
| `Setup-RemoteApp.ps1` | CLI e logica di configurazione |
| `Raman.cmd` | Launcher autonomo: estrae gli script e apre la GUI |
| `README.md` | Documentazione |
| `handoff.md` | Stato del progetto, test e changelog |

## Release

Le release sono pubblicate su [github.com/andreottigiulio/raman/releases](https://github.com/andreottigiulio/raman/releases). L'asset `Raman.cmd` è autosufficiente.

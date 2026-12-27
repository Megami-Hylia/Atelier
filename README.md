<p align="center">
  <img src="assets/logo.png" width="128" alt="Logo di Atelier">
</p>

<h1 align="center">Atelier</h1>

<p align="center">
  L'iPad con Apple Pencil diventa la tavoletta grafica del tuo PC Windows.<br>
  Via cavo USB, con lo schermo del PC sotto la punta. Senza account e senza server esterni.
</p>

<p align="center">
  <a href="https://github.com/Megami-Hylia/atelier/releases/latest"><img src="https://img.shields.io/github/v/release/Megami-Hylia/atelier?label=versione" alt="Ultima versione"></a>
  <a href="https://github.com/Megami-Hylia/atelier/actions/workflows/ipad.yml"><img src="https://github.com/Megami-Hylia/atelier/actions/workflows/ipad.yml/badge.svg?branch=main" alt="Stato della compilazione dell'app per iPad"></a>
  <a href="#cosa-serve"><img src="https://img.shields.io/badge/Windows%2011-iPadOS%2015%2B-444444" alt="Per Windows 11 e iPadOS 15 o successivo"></a>
</p>

<p align="center">
  <img src="assets/atelier-windows.png" width="478" alt="La finestra di Atelier su Windows: ping, monitor, area attiva, posizione e curva di pressione">
</p>

## Download

Clicca sul file: il download parte subito, sempre con l'ultima versione. Servono **tutti e due**.

| Dispositivo | Scarica | Note |
|---|---|---|
| **Computer** · Windows 11, 64 bit | [**Atelier.exe**](https://github.com/Megami-Hylia/atelier/releases/latest/download/Atelier.exe) | Un solo file, niente da installare |
| **iPad** · iPadOS 15 o successivo | [**Atelier.ipa**](https://github.com/Megami-Hylia/atelier/releases/latest/download/Atelier.ipa) | Scaricala sul PC: si installa da lì con Sideloadly |

Altri file: [impronte SHA-256](https://github.com/Megami-Hylia/atelier/releases/latest/download/SHA256SUMS.txt) · [tutte le versioni](https://github.com/Megami-Hylia/atelier/releases)

## Cosa serve

- Un iPad con iPadOS 15 o successivo e un'Apple Pencil compatibile.
- Un cavo USB che trasmetta anche i dati, non solo la corrente.
- Un PC con Windows 11 a 64 bit e [iTunes dal sito di Apple](https://www.apple.com/itunes/download/win64), che contiene il servizio per parlare con l'iPad via cavo.
- Un Apple ID gratuito e [Sideloadly](https://sideloadly.io), per installare l'app sull'iPad.

## Come si avvia

### Sul computer

1. Installa iTunes, poi "Web iCloud" e Sideloadly dalla pagina di Sideloadly. Riavvia il PC.
2. Collega l'iPad, sbloccalo e tocca **Autorizza**.
3. Apri `Atelier.exe`.

L'eseguibile non è firmato, quindi SmartScreen può mostrare un avviso: **Ulteriori informazioni**, poi **Esegui comunque**. Prima puoi confrontare l'impronta con `SHA256SUMS.txt`: `Get-FileHash .\Atelier.exe`.

### Sull'iPad

1. In Sideloadly trascina `Atelier.ipa`, scrivi il tuo Apple ID e premi **Start**.
2. Sull'iPad autorizza il tuo Apple ID in **Impostazioni > Generali > VPN e gestione dispositivo**.
3. Attiva la **Modalità sviluppatore** in **Impostazioni > Privacy e sicurezza** e riavvia (da iPadOS 16).
4. Apri Atelier. Quando sul PC compare "Collegato: puoi disegnare", è pronta.

I passi completi, con le differenze tra le versioni di iPadOS, sono nella [guida](docs/GUIDA.md#installazione).

> **L'app smette di aprirsi dopo 7 giorni?** È il limite di Apple per gli Apple ID gratuiti. Reinstallala con Sideloadly **usando lo stesso Apple ID**: [come fare](docs/GUIDA.md#5-ogni-7-giorni).

## Aggiornare

Chiudi Atelier sul PC, sostituisci `Atelier.exe` e reinstalla `Atelier.ipa` con lo stesso Apple ID, senza cancellare l'app vecchia. Aggiorna sempre tutti e due: se le versioni non vanno d'accordo, Atelier lo dice. Le impostazioni sul PC restano.

## Funzioni

- **Penna vera per Windows:** posizione, pressione e inclinazione arrivano come penna di Windows Ink, senza installare driver.
- **Tutti i campioni della Pencil:** anche quelli che iPadOS raccoglie tra un'immagine e l'altra, per tratti veloci più fedeli.
- **Lo schermo del PC sull'iPad:** vedi il monitor scelto sotto la punta mentre disegni.
- **Gesti con le dita:** due dita spostano e ingrandiscono il foglio, un tocco con due dita annulla, con tre ripete.
- **Palmo sotto controllo:** mentre disegni, e per mezzo secondo dopo, i gesti sono spenti.
- **Area attiva regolabile:** grandezza e posizione, con le proporzioni del monitor. I cerchi restano cerchi.
- **Curva di pressione:** da morbida a dura, con l'anteprima nella finestra.
- **Più monitor:** scegli su quale disegnare.
- **Collegamento automatico:** apri prima il PC o prima l'iPad, è uguale; se stacchi il cavo, si ricollega da solo.
- **Latenza in vista:** ping sul cavo e campioni al secondo, misurati in quel momento.
- **Prova senza iPad:** controlla con un pulsante che la penna di Windows funzioni sul PC.

### Gesti

| Sull'iPad | Sul PC |
|---|---|
| Due dita che si muovono | Sposta il foglio; allargandole o stringendole, zooma |
| Un tocco veloce con due dita | Annulla (Ctrl+Z) |
| Un tocco veloce con tre dita | Ripeti (Ctrl+Maiusc+Z) |

### Programmi di disegno

| Programma | Cosa impostare | Provato |
|---|---|:---:|
| **PhotoCraft** (ArtCraft) | Pressione per la dimensione accesa, Levigatura a 0% | sì, 0.24.6 |
| **Photoshop** | **Use WinTab** spento | no |
| **Krita** | **Windows 8+ (Windows Ink)** come tavoletta | no |
| **Clip Studio Paint** | **TabletPC** come servizio | no |

PhotoCraft è stato provato con un iPad simulato: tratti, pressione, spostamento, zoom, annulla e ripeti. Con Windows Ink legge la pressione ma non l'inclinazione. Per gli altri le impostazioni vengono dalla loro documentazione: i dettagli sono nella [guida](docs/GUIDA.md#programmi-di-disegno).

## Latenza

Misurata con un iPad 9 vero, via cavo, su un PC con Ryzen 7 5700G e monitor 2560 × 1440.

| Cosa | Mediana | 95° percentile |
|---|---|---|
| Ping della penna, andata e ritorno | 1,07 ms | 1,47 ms |
| Un tratto piccolo che compare sull'iPad | 14,6 ms | 16,5 ms |
| Lo schermo intero che cambia | 36,3 ms, circa 27 immagini al secondo | 40,3 ms |

I tempi dell'immagine vanno dalla copia dello schermo a quando l'iPad l'ha ricevuta e preparata. Il ritardo totale che si vede a occhio comprende anche il programma di disegno e i due schermi, e **non è stato misurato**. [Metodo e altre misure](docs/SVILUPPO.md#latenza-cosa-è-stato-misurato).

## Limiti

- Funziona solo via cavo e solo con Windows 11.
- Con un Apple ID gratuito l'app sull'iPad va rinnovata ogni 7 giorni.
- Provata su un solo iPad vero, un iPad di nona generazione con Apple Pencil di prima generazione e iPadOS 26.4. Gli altri modelli non sono stati provati.
- Sull'iPad si vede tutto il monitor, non solo il foglio, e senza il puntatore del mouse. L'immagine è compressa: per giudicare i colori guarda il monitor.
- La penna non entra in un programma aperto come amministratore, se Atelier non lo è.
- Da iPadOS 26 lo schermo intero va scelto nelle impostazioni dell'iPad: [come fare](docs/GUIDA.md#da-fare-una-volta-schermo-intero-e-gesti-dellipad).

Se qualcosa non va, guarda i [problemi comuni](docs/GUIDA.md#problemi-comuni) o apri una [segnalazione](https://github.com/Megami-Hylia/atelier/issues).

## Documentazione

- [Guida](docs/GUIDA.md): installazione passo passo, impostazioni, programmi di disegno, problemi comuni.
- [Sviluppo](docs/SVILUPPO.md): misure, struttura del codice, compilazione e test.
- [Protocollo](protocollo/PROTOCOLLO.md): il formato dei messaggi tra iPad e PC.
- [Novità](CHANGELOG.md): cosa cambia in ogni versione.

## Privacy

Atelier non ha account, pubblicità o statistiche e non si collega a Internet. Tratti e immagini dello schermo passano solo nel cavo, tra il PC e l'iPad, e non vengono salvati. Sul PC resta solo il file delle impostazioni, in `%APPDATA%\Tavoletta`. Apple ID e password si inseriscono in Sideloadly, che è un programma separato, mai in Atelier.

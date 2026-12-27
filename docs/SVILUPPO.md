# Sviluppo di Atelier

- [Latenza: cosa è stato misurato](#latenza-cosa-è-stato-misurato)
- [Modificare il codice](#modificare-il-codice)
- [Pubblicare una versione](#pubblicare-una-versione)

## Latenza: cosa è stato misurato

Il programma mostra il ping di andata e ritorno sul cavo (mediana e 95° percentile degli ultimi 10 secondi) e i campioni al secondo. Sono sempre valori misurati in quel momento.

Misure fatte sul PC di sviluppo (Windows 11, Ryzen 7 5700G); solo l'ultima riga usa il cavo e un iPad vero:

| Tratto | Mediana | 95° percentile |
|---|---|---|
| Dall'invio dell'iPad simulato alla consegna dell'ultimo campione del gruppo a una penna finta (640 campioni) | 0,08 ms | 0,12 ms |
| Dalla penna virtuale di Windows alla finestra che riceve il punto (4 prove da 643 punti, due monitor) | 0,24-0,27 ms | 0,42-0,48 ms |
| Ping di andata e ritorno sul cavo con un iPad 9 vero (280 ping, massimo 1,93 ms) | 1,07 ms | 1,47 ms |

Per l'immagine del monitor, sullo stesso PC a 2560 × 1440: circa 1 ms per copiare lo schermo dalla scheda video, 1 ms per trovare e comprimere un cambiamento piccolo, 6 ms per lo schermo intero.

Sul cavo, con un iPad 9 vero, da quando l'immagine del monitor è copiata a quando l'iPad l'ha ricevuta e preparata:

| Cosa cambia | Mediana | 95° percentile |
|---|---|---|
| Un tratto piccolo (60 × 60 pixel) | 14,6 ms | 16,5 ms |
| Tutto lo schermo, 2560 × 1440, per esempio spostando il foglio | 36,3 ms, circa 27 immagini al secondo | 40,3 ms |

Mentre lo schermo viaggia a pieno ritmo il ping della penna resta a circa 1,2 ms di mediana.

**Non ancora misurati**: il ritardo che si vede a occhio, che comprende anche il programma di disegno e i due schermi, e il tempo tra la punta della Pencil e l'app. Il ping non lo comprende, come non comprende il disegno del programma e il monitor. Da iPadOS 18 l'app chiede la consegna rapida della Pencil: l'effetto non è stato misurato.

## Modificare il codice

| Cartella | Contenuto |
|---|---|
| `protocollo/` | [Formato dei messaggi](../protocollo/PROTOCOLLO.md) e vettori di prova comuni alle due app |
| `windows/app/` | Programma per il PC, C# e .NET 10, senza pacchetti esterni |
| `windows/test/` | Test automatici, anche del collegamento completo contro un iPad simulato |
| `ipad/` | App per l'iPad, Swift e UIKit, senza dipendenze |
| `.github/workflows/ipad.yml` | Prove su Mac e compilazione dell'ipa |

Per il PC serve l'SDK di .NET 10:

```powershell
winget install Microsoft.DotNet.SDK.10
```

Test:

```powershell
dotnet run --project windows/test -c Release
```

Programma in un solo file, in `dist\Atelier.exe`:

```powershell
dotnet publish windows/app -c Release -r win-x64 --self-contained -o dist
```

Per l'iPad basta caricare le modifiche su GitHub: a ogni modifica di `ipad/` parte una nuova compilazione e il file si scarica dalla scheda **Actions**, in fondo all'esecuzione. Con **Run workflow** si può anche provare l'app nel simulatore.

Le cartelle e gli identificativi interni si chiamano ancora `Tavoletta`, il primo nome del progetto: cambiarli farebbe perdere le impostazioni sul PC e trasformerebbe l'app per l'iPad in un'app diversa.

## Pubblicare una versione

1. Aggiorna il numero in `windows/app/Tavoletta.csproj` e `ipad/Info.plist`, e descrivi le novità in [CHANGELOG.md](../CHANGELOG.md).
2. Esegui i test, compila `Atelier.exe` e scarica `Atelier.ipa` dalla compilazione dello stesso codice.
3. Crea la Release con il tag `vX.Y.Z` e questi tre file, sempre con gli stessi nomi perché i link del README puntano lì: `Atelier.exe`, `Atelier.ipa`, `SHA256SUMS.txt`.

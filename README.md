# Mundilfare

En flytende møtetimer for macOS. Et lite panel ligger alltid øverst og viser hvor lang tid som er igjen av det som pågår i kalenderen din: en analog skive i Time Timer-stil, en fremdriftsbar og en liste over hva som kommer etterpå.

![Mundilfare-panelet](docs/panel.png)

- Leser Apple Kalender lokalt (EventKit). Google-kalendere kommer med når de er lagt til i Kalender-appen.
- Swift og SwiftUI. Ingen tredjepartsavhengigheter. Krever macOS 14 eller nyere.
- Endrer aldri noe i kalenderen. Ingen varsler, ingen lyder, ingen telemetri.

## Kom i gang

```bash
./scripts/bundle.sh          # bygger og pakker dist/Mundilfare.app
open dist/Mundilfare.app     # første gang spør macOS om kalendertilgang
```

Velg «Gi full tilgang» når macOS spør. Sier du nei, viser panelet hvor du slår det på i Systeminnstillinger → Personvern.

For å starte appen ved innlogging: flytt `Mundilfare.app` til `/Applications` først, og slå så på «Start ved innlogging» i menylinja. `dist/` blir slettet ved hvert bygg.

Tester: `swift test`

## Slik virker den

**Skiva.** Hele sirkelen er hendelsens totale lengde. Kilen starter full og krymper mot null. Fargen går fra grønn via gul og oransje til rød etter hvor mye som er igjen. De siste fem minuttene er alltid røde. Fargeprikken ved tittelen er kalenderens egen farge.

**Tre visninger.** Bytt med chevronen øverst til høyre eller fra menylinja:

| Visning | Hva du ser |
|---|---|
| Full | Skive, fremdriftsbar og NESTE-liste |
| Mini | Én rad med det som haster mest, og nedtellingen |
| Skjult | Ingenting. Appen lever videre i menylinja |

**Bla mellom dager.** `‹ I dag ›` øverst i full visning. Andre dager vises som en enkel dagsplan. Ved midnatt bytter panelet til den nye dagen av seg selv.

**NESTE.** Viser de neste hendelsene. Chevronen i seksjonen utvider til resten av dagen. Hvor mange som vises sammenslått, velger du i menylinja.

**Menylinja.** Vis eller skjul panelet, bytt mellom full og mini, slå kalendere av og på, og start ved innlogging.

Panelet tar aldri fokus. Klikker du på det mens du skriver i en annen app, beholder den andre appen fokus.

## Må-gjøre-liste (valgfritt)

Under hendelsene kan panelet vise en kort sjekkliste for dagen. Den leses fra én JSON-fil per dag, som du selv eller et skript eller en AI-agent kan skrive:

```
~/Library/Application Support/Mundilfare/mustdo/YYYY-MM-DD.json
```

```json
{
  "date": "2026-07-30",
  "items": [
    { "id": "skriv-tilbud", "text": "Skriv ferdig tilbudet", "done": false },
    { "id": "ring-tannlegen", "text": "Ring tannlegen", "done": true }
  ]
}
```

- Finnes ikke fila, vises ikke seksjonen.
- Klikk på en rad for å krysse av. Appen skriver tilbake til samme fil (`done`, `doneAt`, `updated`).
- `id` skrives aldri om, så den kan brukes som nøkkel på tvers av skrivinger.
- Ukjente felt gjør ikke fila ugyldig, men forsvinner når appen lagrer en avkrysning.
- Endringer fra andre programmer plukkes opp av seg selv, vanligvis på under ett sekund.
- Maks fem punkter vises.
- Vil du ha fila et annet sted, sett miljøvariabelen `MUNDILFARE_MUSTDO_DIR` eller `defaults write app.mundilfare mustDoRoot "~/en/annen/mappe"`.

## Utvikling uten kalender

```bash
MUNDILFARE_USE_MOCK=1 ./dist/Mundilfare.app/Contents/MacOS/Mundilfare
```

Flere scenarier: `MUNDILFARE_MOCK_EMPTY=1` (tom dag), `MUNDILFARE_MOCK_NEXT_ONLY=1` (bare kommende), `MUNDILFARE_MOCK_TRANSITION=1` (noe slutter og starter om ~70 s), `MUNDILFARE_MOCK_URGENCY=1` (alle fargefasene samtidig) og `MUNDILFARE_MOCK_REFERENCE=1` (skjermbildet over, med frosset klokke 13:10). Test-krokene (skjermbilder, simulerte klikk og lignende) finnes bare i utviklingsbygg (`./scripts/bundle.sh debug`) og står dokumentert i `Mundilfare/MundilfareApp.swift`.

## Kjente begrensninger

- Google-kalendere speiles med 1–5 minutters forsinkelse, styrt av kontoinnstillingen i Kalender-appen. Appen ber om synk omtrent hvert minutt, men macOS bestemmer.
- Kalenderfargene fra EventKit kan avvike litt fra fargene på nett.
- Designet er tegnet i Inter. Uten Inter installert brukes SF Pro.

## Lisens

MIT. Se [LICENSE](LICENSE).

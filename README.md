# KeyboardBacklightToggle

Malá menu bar appka pro macOS, která umí **ručně** zapnout/vypnout podsvícení
klávesnice a pamatuje si poslední použitou hodnotu jasu — na rozdíl od
některých existujících nástrojů (např. Keylit), které po vypnutí neumí
vrátit původní jas.

Žádná automatika podle okolního světla, žádný časovač nečinnosti — jen
ruční přepínání přesně tak, jak si zvolíš.

## Proč tahle appka vznikla

macOS nabízí v Nastavení systému jen: slider jasu, "Adjust keyboard
brightness in low light" (automatika podle senzoru) a "Turn keyboard
backlight off after inactivity" (časovač). Chybí jednoduchý přepínač
zapnuto/vypnuto s pamětí poslední hodnoty. Tahle appka to doplňuje.

## Jak appka funguje (technické pozadí)

macOS řídí podsvícení klávesnice interně přes nezdokumentovanou třídu
`KeyboardBrightnessClient` v privátním frameworku
`/System/Library/PrivateFrameworks/CoreBrightness.framework`. Stejný
framework používá System Settings i klávesy jasu.

Protože jde o privátní (nezdokumentované) API, appka se k němu váže za
běhu přes Objective-C runtime (`class_getInstanceMethod` +
`method_getImplementation`), místo aby proti němu linkovala staticky.
Klíčové detaily zjištěné za běhu (`method_getTypeEncoding`), které jinde
nejsou zdokumentované:

- `setBrightness:forKeyboard:` vrací `BOOL`, jas je `float`, ID klávesnice
  je **`unsigned long long` (UInt64), ne `Int`** — použití `0` jako ID
  volání tiše "uspěje", ale nic se nestane, protože jde o neplatné ID.
- Skutečné ID se získá přes `copyKeyboardBacklightIDs` a případně
  `isKeyboardBuiltIn:` pro výběr vestavěné klávesnice.

## ⚠️ Důležitá upozornění

- **Používá privátní/nezdokumentované API.** Apple ho může kdykoli v
  budoucí verzi macOS přejmenovat nebo změnit. Pokud appka po aktualizaci
  systému přestane fungovat, není to nutně chyba appky.
- **Není a nemůže být na Mac App Store** — Apple soukromá API při review
  odmítá.
- Appka **není podepsaná ani notarizovaná**. Při prvním spuštění staženého
  `.app` ti macOS Gatekeeper pravděpodobně ukáže varování o neověřeném
  vývojáři. Řešení: Nastavení systému → Soukromí a zabezpečení → dole najdi
  hlášku o zablokované appce → "Otevřít i tak". Případně appku sestav sám
  ze zdrojového kódu (viz níže) — tím se problém s Gatekeeperem úplně
  obejde, protože appka nemá quarantine flag.
- Testováno na macOS 26 (Tahoe), Apple Silicon (M1). Na jiných verzích/
  architekturách nemusí ID a signatury sedět beze změny.

## Sestavení ze zdrojového kódu

Vyžaduje Xcode Command Line Tools (`xcode-select --install`).

```bash
git clone <url-tohoto-repozitáře>
cd KeyboardBacklightToggle
./build_app.sh
mv KeyboardBacklightToggle.app /Applications/
```

Skript zkompiluje binárku (`swift build -c release`), sestaví `.icns`
ikonu z `AppIcon.iconset` a poskládá `KeyboardBacklightToggle.app`.

## Použití

Appka běží jako menu bar ikonka (bez okna, bez Docku). Menu obsahuje:

- **Zapnout podsvícení** — vrátí naposledy použitý jas
- **Vypnout podsvícení**
- **Nastavit na 25/50/75/100 %**
- **Ukončit**

Pro automatické spuštění po přihlášení: Nastavení systému → Obecné →
Přihlašovací položky → `+` → vyber appku v `/Applications`.

## Poznámky k dalšímu vývoji

Nápady na rozšíření, kdyby to někoho zajímalo:
- Klávesová zkratka pro rychlé zapnutí/vypnutí
- Detekce a zobrazení stavu "zamčeno systémem" (`isBacklightSaturatedOnKeyboard:`)
- Fade animace při zapnutí/vypnutí (`setBrightness:fadeSpeed:commit:forKeyboard:`)

## Licence

Public domain / Unlicense — dělej si s tím, co chceš, žádné zásluhy
nejsou potřeba. Viz `LICENSE`.

## Poděkování

Objevení třídy `KeyboardBrightnessClient` a ověření, že přes CoreBrightness
funguje i na Apple Silicon, je založené na práci projektů
[KBPulse](https://github.com/EthanRDoesMC/KBPulse) a
[TwinKley](https://github.com/emrikol/TwinKley).

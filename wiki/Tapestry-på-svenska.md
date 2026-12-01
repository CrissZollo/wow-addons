# Tapestry på svenska

🇬🇧 [[Read in English|Tapestry]]

Avklarade uppdrag som bilder som fylls i: varje berättelse, område och dungeon är en kartmålning, och varje uppdrag du lämnar in väver in en bit till i färg.

## Vad den gör

Varje berättelse (en kedja av uppdrag), område och dungeon är ett **kapitel**. Bilden är områdets egen målning
från världskartan, uppdelad i en bit per uppdrag. Bitar du inte gjort är bleka och grå, klara bitar har full
färg. När sista uppdraget är inlämnat är bilden hel och får en guldram.

Fönstret har tre flikar:

| Flik | Kapitel |
|---|---|
| **Stories** (berättelser) | Handplockade berättelser (listan nedan), plus uppdragen för din klass |
| **Zones** (områden) | Varje område och stad, med alla uppdrag din karaktär kan göra där: ungefär 40 per sida, sorterade efter nivå |
| **Dungeons** | Varje dungeon och raid som har uppdrag |

Varje kapitel har bara uppdrag som din ras, sida och klass kan ta. Upprepningsbara uppdrag, yrkesuppdrag,
högtidsuppdrag och frivilliga uppdrag (de som bara skickar dig vidare till någon annan) räknas inte, så varje
område kan nå 100 %.

| Funktion | Vad den visar / gör | När |
|---|---|---|
| Summor | Ovanför listan: hur många av flikens uppdrag du gjort och hur många bilder som är hela | Alltid, i fönstret |
| Vävning | Bitar du blivit klar med sedan du sist tittade tonar fram med ett guldsken | När du öppnar ett kapitel |
| Bitens info | Uppdragets namn och nivå, om det är klart, och vad det går ut på | När du håller musen över en bit |
| Nästa steg | Berättelsens nästa uppdrag har en guldkant och står under bilden | Alltid |
| Lapp vid inlämning | En liten lapp högst upp på skärmen: *"A new piece is woven: 5 of 18."* ("En ny bit är invävd: 5 av 18."), och områdets framsteg också. Klicka för att öppna kapitlet | När du lämnar in ett uppdrag som hör till ett kapitel |

**Berättelserna** (fliken Stories): din ras startområde, sedan berättelser för din sida (texterna i spelet är på engelska):

| Båda sidor | Alliance | Horde |
|---|---|---|
| Zephras Isle (nivå 6-13, WoW Forevers egen berättelse)<br>Stranglethorn: Big Game Hunter<br>Western Plaguelands<br>Eastern Plaguelands: Darrowshire<br>Blasted Lands: Rakh'likh | Elwynn Forest, Dun Morogh eller Teldrassil<br>Darkshore: The Tower of Althalaxx<br>Westfall: The Defias<br>Duskwood: Morbent Fel<br>Duskwood: The Legend of Stalvan<br>Ashenvale: Raene's Cleansing<br>Stormwind: The Missing Diplomat<br>Feralas: Rise of the Silithid | Durotar, Mulgore eller Tirisfal Glades<br>The Barrens<br>Orgrimmar: Hidden Enemies<br>Silverpine Forest<br>Hillsbrad: Battle of Hillsbrad<br>Thousand Needles: Final Passage<br>Stranglethorn: Saving Yenniku<br>Arathi Highlands: Trol'kalar |

## Ladda ner

| Windows | Linux (Wine / Proton) |
|---|---|
| [Tapestry-Windows.zip](https://github.com/CrissZollo/wow-addons/releases/download/Tapestry-v1.0.0/Tapestry-Windows.zip) | [Tapestry-Linux.zip](https://github.com/CrissZollo/wow-addons/releases/download/Tapestry-v1.0.0/Tapestry-Linux.zip) |

Äldre versioner finns på [releasesidan](https://github.com/CrissZollo/wow-addons/releases).

## Det här behöver du

| | Windows | Linux |
|---|---|---|
| WoW Forever | Installerat via Battle.net | Installerat via Battle.net i Heroic, Lutris, Steam (Proton), Bottles eller Wine |
| Något annat | Nej, allt finns med i nedladdningen | Python 3.8 eller nyare för installationen och uppdateraren (finns redan i de flesta distributioner) |

## Installera

- **Windows:** packa upp zippen, dubbelklicka på **Install Tapestry.bat**, starta om WoW. Steg för steg: [Installera på Windows → Tapestry](Installera-på-Windows#tapestry)
- **Linux:** packa upp zippen, kör `bash install.sh`, starta om WoW. Steg för steg: [Installera på Linux → Tapestry](Installera-på-Linux#tapestry)

## Kolla att det fungerar

- Klicka på **AddOns** på karaktärsskärmen: **Tapestry** är ibockad.
- I spelet finns en liten kartknapp vid kanten av minikartan. Klicka på den, eller skriv `/tapestry`:
  fönstret öppnas med dina kapitel till vänster och en bild till höger.
- Uppdrag du gjort innan du installerade räknas direkt, så en karaktär som spelat ett tag har redan
  färgade bitar.

## Så använder du den

| I spelet | |
|---|---|
| `/tapestry` eller knappen vid minikartan | Öppna eller stäng fönstret (**Esc** stänger också) |
| Klicka på **Stories**, **Zones** eller **Dungeons** | Byt lista |
| Klicka på ett kapitel till vänster | Visa dess bild. Scrolla listan med mushjulet |
| Håll musen över en bit | Se vilket uppdrag den är |
| Dra knappen vid minikartan | Flytta den runt minikartan |
| `/tapestry minimap` | Göm eller visa knappen vid minikartan |
| `/tapestry replay` | Väv in alla klara bitar igen, bara för att det är snyggt |

## Inställningar

Inga. Fönstret kommer ihåg vilket kapitel du tittade på sist för varje karaktär, och var knappen vid minikartan sitter.

## Uppdatera

Sker automatiskt: Addon Updater installerar nya versioner, se [[Automatiska uppdateringar]]. Nya kapitel kommer på samma sätt.

## Avinstallera

Radera mappen `Tapestry` i `_forever_/Interface/AddOns`. Addon Updater slutar då uppdatera den ([[Automatiska uppdateringar]]).

## Kända begränsningar

- Uppdragsdatan kommer från Questies databas för WoW Forever, som fortfarande fylls på: några uppdrag kan
  saknas, eller ligga i ett område där de inte går att göra. Fastnar ett område under 100 %, håll musen över de
  grå bitarna för att se vad som är kvar, och säg till om ett uppdrag som inte finns.
- PvP-uppdragen på Darkspear Islands och slagfältsuppdrag är inte med.
- Dungeons har inga kartmålningar i WoW Forever, så en dungeons bild är området den ligger i (Deadmines visar Westfall).
- Testad på Linux (Heroic), inte på en Windows-dator än. Om en bild är tom eller bara brun, säg till vilket kapitel det gäller.
- Mer: [[Skillnader mellan Windows och Linux]] och [[Felsökning]].

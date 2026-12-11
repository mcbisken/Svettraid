# Svettraid — bossvarningar för WoW: Forevers raider

Ett fristående addon (alla klasser) för **Hyjal Summit** (20), **The Barrow Deeps** (10) och **Onyxia's Lair** (40)
i World of Warcraft: Forever (klient 1.60.1, `## Interface: 16001`). Öppnas med `/svettraid` eller `/sr`.
Version 0.1.0. All text i spelet är på engelska, kommentarerna i koden på svenska.

## Installation
**WowUp**: Get Addons, Install from URL, och klistra in det här repots adress. WowUp hämtar zip-filen ur den senaste
releasen och håller addonet uppdaterat.

**För hand**: ladda ned `Svettraid-vX.Y.Z.zip` från Releases och packa upp mappen `Svettraid` i
`World of Warcraft\_forever_\Interface\AddOns\`.

**Från källkoden**:
```
powershell -ExecutionPolicy Bypass -File tools\install.ps1
```
Kopierar `Svettraid\` till `C:\SPEL\World of Warcraft\_forever_\Interface\AddOns\Svettraid` (annan mapp: `-WowDir`).
Skriv `/reload` i spelet.

## Varför det inte fungerar som DBM brukade
Forever kör retail-klienten med Midnights addon-begränsningar. I en raid är combat-loggen stängd, dina debuffar går inte
att läsa, bossens target och spell-ID:n är "secret", och raiderna har inga bossramar. Ett addon kan alltså inte själv
se att du har fått Fixate. Det som går är att be **spelet** göra jobbet, och det är så Svettraid är byggt (samma vägar
som DBM och BigWigs använder i Forever, lästa ur Blizzards egen UI-kod för build 1.60.1.71346).

## Så får du veta att något är på dig
| Väg | Vad du märker | Hur |
|---|---|---|
| Röst när debuffen landar | "Fixate on you. Run." (eller ett larm) | Spelet spelar en ljudfil när en viss debuff läggs på dig (`C_UnitAuras.AddAuraSound`). 20 förmågor i bossdatan (35 spell-ID:n) har ett ljud: Fixate (Khalith och Wild Spirit), Mycosis, Heaven's Wrath, Arcane Bloom, Chaos Brand, Ruination, Reeking Miasma, Soul Rip (alla tre varianterna), Lunar/Umbral Mark, Lunar/Umbral Fire, Serrated Barb, Crushing Brambles, Crushing Waters, Power Overwhelming, och fyra hos de odödade bossarna. Rösterna säger det loggarna visar: "run out", "keep away from others", "you are marked", "you are trapped", "curse", "bomb", "fixate". Ett ljud lovas bara där en källa visar en debuff på spelaren: Chillhowls Stalagmite Upheaval och Snowlder Toss har inget (ingen källa visar en debuff, och DBM skriver att spelet döljer målet), Snowlder Toss visas i stället via castens längd (se nedan). |
| Privata auror | Ikon med nedräkning bredvid karaktären | Khaliths Fixate är en privat aura. Spelet ritar den i Svettraids ruta (`AddPrivateAuraAnchor`) och lägger sin egen varningstext under. |
| Boss-debuffar på dig | Ikon, namn och tid bredvid karaktären | Spelets aura-container med filtret "boss-aura" (eller "allt som inte kommer från en spelare"). Raden byggs en gång och ställs om på plats. |
| Bossen har dig som target | Röd text, t.ex. "FIXATE ON YOU — RUN, STAY OFF THE WEBS" | Spelet tänder texten (`SetAlphaFromBoolean` på en secret jämförelse). Tyst: addonet får aldrig veta svaret. Bossen måste vara ditt target, focus eller ha en namnskylt. Av för tanks. |
| En cast siktade på dig | "SNOWLDER ON YOU — MOVE" i 2,5 s | Chillhowls Snowlder Toss känns igen på castens längd (1,5 s; hans andra är 1 s). Målet är den han vänder sig mot under casten. Spelet tänder texten om det var du; namnet skrivs i flödet. Tyst av samma skäl. |
| Bossen viskar till dig | Stor röd ruta, larm, skärmen blinkar | `RAID_BOSS_WHISPER`. |

## Det som känns igen på bossens castbar
Spell-ID:t är secret, men att en boss castar, hur länge, och om den kanaliserar går att se. Svettraid använder samma
kännetecken som DBM:s Forever-moduler (`boss.signals` i bossdatan, `Modules/Casts.lua`):

| Boss | Kännetecken | Vad som händer |
|---|---|---|
| Bandalar | hans enda kanalisering (Force of Nature) | "TREANTS"; Treants, Entangling Roots och Heaven's Wrath räknas om från den |
| Ancient of Decay | hans enda kanalisering (Putrefaction) | "PUTREFACTION"; Spore Explosions 6 s senare, nästa Putrefaction 51 s senare |
| Gharalis | en cast som blir klar efter 3 s (Rotting Spit; Boiling Scream tar 2 s) | nästa Rotting Spit räknas från den |
| Gharalis | han går inte längre att angripa | "KATHRIS' GHOST IS OUT"; hans timers stoppas |
| Gharalis | hans första cast efter det | "GHARALIS IS BACK"; Boiling Scream om 6 s |
| Kathris | en cast som fortfarande pågår efter 2,3 s (Soul Tether; hennes andra är slut vid 2,0 s) | "SOUL TETHER"; Souls spawn om 5,7 s, Malady senast 30,7 s senare |
| Chillhowl | hans enda kanalisering (Frigid Squall) | "FRIGID SQUALL"; Furious Smash om 11 s, Snowlder Toss om 18 s, nästa Squall om 51 s |
| Chillhowl | en cast som blir klar efter 1,5 s (Snowlder Toss) | texten på den som casten siktade på (se ovan) |

Bossen måste synas som ditt target, focus eller med en namnskylt. Syns inget rullar timers vidare på tiderna från pull.
Varningarna kan stängas av under Casts & warnings; timers följer kännetecknen ändå.

## Övrigt i addonet
- **Bossens casts**: namn, ikon, castbar och vem den siktar på, med "ON YOU!" under (tänds av spelet). Bossen känns igen som
  dödskalle-level och fientlig, eftersom raiderna saknar bossramar.
- **Timers från pull** för alla 19 dödade bossar (87 timers): medianer ur loggstudien, märkta `~`, och tiden är när
  förmågan landar (för interrupts och Snowlder Toss: när casten börjar). En timer upprepas bara när loggarnas spridning är
  liten (högst ca 1,5 s per varv), när cykeln är fast (Stillwinds stanser på 92,2 s, Baelins former på 70,4 s) eller när ett
  kännetecken ger en ny startpunkt; annars visas bara första tillfället ("First Wild Slash", "First Boulder Toss") och
  takten står i förmågans text. Inga timers för det som följer en form eller fas som ett addon inte kan se: The Wild Kings
  former och Minderels fas 2 (DBM har inga heller); deras tider står i texten. Stor ruta 5 s innan för det viktigaste (Furious Smash, Hurricane, Crushing Brambles,
  Singularity, Horror, Dreamfall-casten, Well of Sorrows enrage vid 4:00 ...), en rad i flödet för resten, bara stapel för
  tankens egna. En stapel i taget per timer.
- **Egna påminnelser**: text vid en tid, valfritt upprepad, per boss eller i varje fight. `/sr remind 1:30 Spread out`.
- **Taktik per boss och roll** (tank, healer, dps): i chatten när du tar bossen som target, i fönstret under Bosses, eller i
  gruppens chatt med `/sr tactics post`. 23 bossar, 178 förmågor, och per boss vad loggarna visar (antal kills, längd, liv).
  Varje förmåga har två texter: en rad om vad du gör (högst 64 tecken; den står i varningsrutan mitt i en fight och i
  chatten) och allt som är känt (tider, skada, dödsfall, avstånd, vad guiderna säger; den står i bossfliken). Varje förmåga
  kan stängas av.
- **Raidverktyg**: pull-timer (ledare/assist startar spelets nedräkning för hela raiden), paus-timer som andra med
  Svettraid ser, ready check (ljud + vilka som inte var redo), varning för sliten utrustning, kill/wipe med tid och bästa
  tid per boss, combat-logg automatiskt i raider (av som standard), versionskoll.
- **Spelets egna bossvarningar och tidslinje** (`ENCOUNTER_WARNING`, encounter timeline) visas om spelet skickar dem.
  Enligt DBM gör Forevers raider inte det än; `/sr debug` visar om någon har setts.
- **Flyttbara ramar** (`/sr unlock`), skala per ram, uppläsning med spelets text-till-tal.

## Kommandon
| Kommando | Gör |
|---|---|
| `/sr` | inställningarna |
| `/sr pull [sek]`, `/sr break [min]` | pull- och paus-timer (0 avbryter) |
| `/sr remind 1:30 text` | egen påminnelse, för ditt targets fight eller varje fight |
| `/sr tactics [boss]`, `/sr tactics post [boss]` | taktik i chatten, eller i gruppens chatt |
| `/sr boss [namn]` | bossen i fönstret |
| `/sr role tank\|healer\|dps\|auto` | din roll |
| `/sr test [you\|high\|medium\|low\|bars\|cast\|all]` | provvarningar |
| `/sr unlock`, `/sr lock` | flytta ramarna |
| `/sr version` | vilka i gruppen som har Svettraid |
| `/sr debug`, `/sr report` | vad addonet ser i klienten (report ger text att kopiera) |

## Källor (hämtade 2026-12-11, två dagar efter att raiderna öppnade)
- **Loggstudien i MyBossSuite** (`docs/strats`, 2026-12-10): 6-40 Warcraft Logs-kills per boss för alla 19 dödade bossar,
  Onyxia inräknad (30 Forever-kills). Härifrån kommer tider, skada, dödsorsaker, avstånd och antal. Där loggarna säger
  något annat än guiderna står loggarnas uppgift som fakta och guidens som "Guides: ...".
- **DBM-Raids-Forever** (2026-12-10): encounter-ID:n, debuff-ID:n för ljud, och hur casts känns igen utan combat-logg.
- **ForeverRaidAlerts** (2026-12-10) och MyBossSuites timerdata: spell- och NPC-ID:n per encounter, tider med spridning
  per förmåga, Onyxias nya adds.
- Guider: umbralmarket.com, talentsforever.com, conquestcapped.com, method.gg, wowhead.com/forever, timesaver.gg,
  kami-labs.fr, warcrafttavern.com. Härifrån kommer skadetyper, radier och några spell-ID:n (guidernas Wowhead-länkar).
- **Faktagranskning 2026-12-11**: varje boss är läst en gång till mot loggstudien, DBM, FRA och timerdatan, uppgift för
  uppgift. Det som ändrades: tider som angav castens början flyttades till när förmågan landar, timers som sprider mer än
  1,5 s upprepas inte längre, påståenden som bara guiderna gör är märkta "Guides:", ljud som ingen källa belägger togs
  bort, och i varje lista med ID:n står loggarnas ID först. Inget spell- eller NPC-ID är påhittat: alla finns i en
  primärkälla (206 st) eller i en guides Wowhead-länk.
- API: Blizzards UI-källkod för Forever (Gethe/wow-ui-source, grenen `forever`). Addonet är granskat mot den: anropens
  argument, händelsernas innehåll och var ett secret-värde får användas.
- Varje förmåga i `Svettraid/Data/Raids.lua` är märkt `src = "log"` (sedd i loggar, 156 st), `"dm"` (bara ur spelfilerna, 17)
  eller `"guide"` (en guide eller en annan bossmod påstår det, loggarna visar det inte, 5). Barrow Deeps boss 6-9 är inte dödade av någon än: deras data kommer bara ur
  spelfilerna, de har inga timers, och de är märkta så i fönstret.

## Filer
`Svettraid/Core.lua` (secret-säker läsning, händelser, sparad data), `Data/Raids.lua` (bossdatan), `Modules/` Sound, Alert
(varningsruta, flöde, blinkning), Bars (timers), Encounter (fight, historik), Warnings, Timeline, Casts (cast-ruta och
kännetecken), OnYou, Reminders, Tools, Journal, Report, `UI/Options.lua`, `Slash.lua`, `Media/` (7 toner + 10 röster).
Ljuden räknas fram av `tools/make_svettraid_sounds.py`. Rösterna kommer från Windows egen talsyntes (System.Speech).

## Tester
```
pip install lupa
python tests/run_tests.py
```
Egen mock (`tests/wowmock.lua`) med secret-värden som addonet inte kan titta i, och en strikt widget-mock där
felstavade metoder ger fel. 72 scenarion: bossdatan (alla fält, unika nycklar, encounter-ID:n och spell-ID:n, signaler och
timers som hänger ihop, stickprov mot loggstudien), bossigenkänning, kill/wipe-historik, varningsnivåer, debuff-ljuden (per
raid, aldrig under en encounter, avstängda förmågor), privata auror, debuff-raden (en container, omställd på plats, väntar
när den inte går att bygga), boss-target med secret och läsbart svar, casts, kännetecknen (Bandalars kanalisering, Kathris
långa cast, Gharalis spott, spöke och återkomst, Chillhowls Snowlder Toss med secret och läsbart mål), timers (roller, listor,
stopp, en stapel i taget, enrage), egna påminnelser, pull/paus/ready check/hållbarhet/taktik, fönstrets flikar och varje
boss i bossfliken, alla kommandon, en hel fight med allt secret, och faktagranskningens rättelser (vilka timers som
upprepas, Stillwinds och Baelins cykler, vilka förmågor som har ljud, ID:nas ordning, raden "vad du gör" per förmåga).
4468 kontroller, 0 fel (2026-12-11). Körs också av
`.github/workflows/tests.yml`.

## Inte verifierat i riktiga klienten
Inget av detta har körts i spelet. Testerna visar att koden gör det den ska mot en mock; de visar inte att Forever beter
sig som mocken. Det här är det viktigaste att kolla, mest osäkert först:
1. **Att spelet spelar rösten när Fixate landar.** `/sr debug` ska visa "N of N debuff sound(s) registered". Står det
   0 av N vägrar klienten registreringen. Spelas inget ljud fast det är registrerat är spell-ID:t fel (källornas ID kan vara
   castens och inte debuffens) eller så tar spelet inte debuffar där.
2. **Privata auror**: att Fixate-ikonen dyker upp i rutan bredvid karaktären.
3. **Boss-debuff-raden**: om bossarnas debuffar är märkta som boss-auror. Syns inget, byt till "everything not cast by a
   player" under On you. `/sr debug` säger om raden gick att bygga.
4. **"BOSS IS TARGETING YOU"**: att texten tänds och släcks rätt. `SetAlphaFromBoolean` anropas med spelets standardvärden.
5. **Kännetecknen på castbaren**: att casts verkligen har de längder DBM har mätt (Soul Tether, Rotting Spit, Snowlder
   Toss), att `UNIT_TARGETABLE_CHANGED` kommer när Gharalis försvinner, och att hans första cast efteråt är hans egen och
   inte spökets. `/sr debug` har raden "cast signals" (antal sedda, den senaste, och händelser klienten saknar).
6. **Bossens casts**: att namn och ikon syns när spell-ID:t är secret, och att castbaren rör sig.
7. **Timers**: att `~`-tiderna stämmer på någon sekund när. De är medianer från andras loggar.
8. **Addon-meddelanden under en fight** (paus-timer, versionskoll): spelet kan vägra dem; då säger addonet det.
9. **Pull-timern** som ledare (spelets nedräkning), ready check och paus mellan två med addonet.
10. Fönstret: att alla flikar ser rätt ut (mallar och teckensnitt är de addonet Farseer redan använder).

## Att testa i spelet (i den här ordningen)
1. `/sr` öppnar fönstret. `/sr test` visar röd ruta, blinkning och rösten "Fixate on you. Run.". `/sr test all` även staplar och cast-ruta.
2. `/sr unlock`, flytta ramarna, `/sr lock`.
3. Utanför raid: `/sr debug` och läs raderna "on you, debuff sounds" och "on you, boss debuff row" (ska stå "ready, shown in raid instances").
4. Gå in i The Barrow Deeps: chatten ska säga raidens namn. `/sr debug`: raiden känd, debuff-ljud registrerade, "boss debuff row: active".
5. Ta Khalith som target före pull: taktiken för din roll skrivs i chatten. Under Bosses står loggarnas siffror, timers och kännetecken.
6. Pull: staplarna `~ Ruinous Blight` (och `~ Dreadful Pierce` för tank) ska räkna ned. Når den 0 när skadan kommer?
7. När du får Fixate: hörs rösten? Syns ikonen bredvid karaktären? Tänds den röda texten (ha Khalith som focus eller med namnskylt)?
8. Efter fighten: kill/wipe-raden i chatten. `/sr report` och kopiera texten.
9. Chillhowl (ha honom som target eller focus): kommer "FRIGID SQUALL" när han börjar kanalisera, och flyttar sig `~ Furious Smash` till 11 s?
   Tänds "SNOWLDER ON YOU — MOVE" när snöbollen är din, och bara då? Kommer `~ Snowlder Toss cast` 18 s efter varje Squall?
   Får du en debuff av Stalagmite Upheaval eller Snowlder Toss? Skriv i så fall upp dess namn: då kan den få ett ljud.
10. Well of Sorrow: `~ ENRAGE` vid 4:00 om fighten drar ut.
11. Hyjal, Gharalis: kommer "KATHRIS' GHOST IS OUT" när han försvinner, och "GHARALIS IS BACK" när han reser sig?
    Kathris: kommer "SOUL TETHER" och `~ Souls spawn` (och inte vid Shriek eller Shrouding Bolt)?
12. `/sr debug` efter en fight: raden "cast signals".
13. Tracker Stillwind: byter han till froststans när `~ Frost stance` når 0 (0:46), och kommer Howling Wind vid `~ Howling Wind` (1:00)
    och `~ Second Howling Wind` (1:29)? Council of Thorns: stämmer `~ Baelin's roar: stun in 4 s` (1:02) även andra varvet (2:12)?
14. När en boss castar något du känner igen: står det en kort rad under namnet i varningsrutan (t.ex. "Everyone but the tank: 20 yd from him."),
    och hela beskrivningen under Bosses?

## Release
`.github/workflows/release.yml`: en tagg som `v0.1.0` kör testerna, kontrollerar att taggen stämmer med `## Version` i
`Svettraid/Svettraid.toc`, zippar mappen `Svettraid/` och skapar en release som WowUp hittar. Faller testerna blir det
ingen release.

## Öppna beslut
- **Rösterna** är gjorda med Windows inbyggda talsyntes. Vill du hellre ha bara toner, eller en egen inspelning, byts de i
  `tools/make_svettraid_sounds.py`. Rösterna "go to the edge", "into the water" och "move" finns kvar som filer men
  används inte längre: källorna gav inget stöd för dem.

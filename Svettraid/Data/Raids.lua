-- Bossdata för Forevers första raider (fas 1): Hyjal Summit (20), The Barrow Deeps (10), Onyxia's Lair (40).
--
-- Research 2026-12-11, två dagar efter öppningen. Varje uppgift är kontrollerad mot primärkällorna:
--   * MyBossSuites loggstudie (docs/strats, 2026-12-10): 6-40 Warcraft Logs-kills per boss, mätta tider,
--     skada, dödsorsaker, avstånd, dispels. Här kommer tider, siffror och "ur loggarna".
--   * DBM-Raids-Forever (2026-12-10): encounter-ID:n, debuff-ID:n för ljud, och hur bossens casts känns
--     igen utan combat-logg (kanalisering, castens längd, omålbar boss). Dess kommentarer om egna pulls.
--   * ForeverRaidAlerts (2026-12-10) och MyBossSuites timerdata: spell- och NPC-ID:n per encounter, tider
--     med spridning per förmåga (också räknat från bossens form eller fas), Onyxias nya adds.
--   * Guider (umbralmarket.com, talentsforever.com, conquestcapped.com, method.gg, wowhead.com/forever,
--     timesaver.gg, kami-labs.fr, warcrafttavern.com): vad förmågorna gör enligt spelfilerna (skadetyp,
--     radie, effekter) och spell-ID:n ur deras Wowhead-länkar. Det som bara guiderna säger står som
--     "Guides: ..." i texten. Där guider och loggar säger olika står det uppmätta, och guiden som "Guides:".
--
-- src per förmåga:  "log" = sedd i kill-loggar,  "dm" = bara ur spelfilerna,  "guide" = en guide eller en
-- annan bossmod påstår det, loggstudien visar det inte.
-- I en lista med ID:n står de som finns i loggarna först (det första ger ikonen); ID:n som bara guiderna
-- länkar till står sist.
-- Barrow Deeps boss 6-9 är inte dödade av någon än: bara spelfilernas data. Se över när de har dödats.
--
-- Tider är sekunder från pull och anger när förmågan landar (för interrupts: när casten börjar).
-- De är medianer: därför märks timers med "~". En timer upprepas bara när loggarnas spridning är liten
-- (högst ca 1,5 s per varv, och DBM eller FRA säger inte emot) eller när bossen själv ger en ny
-- startpunkt (signals); annars visas bara det första tillfället, så att ingen stapel driver iväg.
-- Förmågor som följer bossens form eller fas (The Wild King, Minderels fas 2) har ingen timer: formen
-- och fasen går inte att se utan combat-logg. Deras tider står i texten.
--
-- Fält per förmåga:
--   key, name      nyckel (för av/på) och namn som i spelet
--   id             spell-ID eller lista med ID:n (cast och debuff har ofta olika)
--   kind           you / move / spread / tank / dispel / interrupt / adds / fear / frontal / raid / phase / burn / info
--   level          3 = på dig, 2 = hög, 1 = mellan, 0 = upplysning
--   you            true = en debuff som hamnar på en spelare (belagt i en källa): spelet får spela ljudet när
--                  den kommer på dig. Sätts inte för förmågor där ingen källa visar en debuff på målet.
--   voice          rösten som spelas då (nyckel i OnYou.VOICES; nil = "runout")
--   roles          vilka den angår: "tank", "healer", "dps" (nil = alla)
--   act            vad du gör, på en rad (högst 64 tecken): det som står i varningsrutan mitt i en fight
--   text           allt som är känt om den: tider, skada, dödsfall, avstånd, och vad guiderna säger (bossfliken)
-- Fält per boss:
--   encounter      ID:t i ENCOUNTER_START
--   names          namn spelet kan använda (små bokstäver): encounterns namn, bossarnas namn, delar av dem
--   stats          mätt i loggarna: antal kills, längd, liv
--   target         text när bossen har dig som target och du inte är tank (nil = standardtexten)
--   targetFrom     bara enheter vars namn innehåller detta räknas för target-texten (när namnet går att läsa)
--   signals        det som går att se på bossens castbar under fighten (som DBM gör), se Modules/Casts.lua:
--                  { key, on = "channel"       bossen börjar kanalisera (dess enda kanalisering)
--                         on = "done", min, max  en cast som blev klar efter min-max sekunder
--                         on = "long", at        en cast som fortfarande pågår efter at sekunder
--                         on = "untargetable"    bossen går inte längre att angripa
--                         on = "return"          bossens första cast efter det
--                    gap = räknas högst så ofta, label = vad det är (i bossfliken),
--                    text/tip/level = varning när den syns, ability = förmågan den hör till (om inte key),
--                    dodge = text som spelet tänder om castens mål var du, feed = rad i flödet med målets namn }
--   tips           taktik per roll: all / tank / healer / dps
--   timers         { at = sekunder eller lista (nil = bara från en signal), every = upprepning,
--                    stop = inga fler efter, from = signalens nyckel, after = sekunder efter signalen,
--                    halt = signal som stoppar timern, text, tip, level, roles }
--                  level 2 = stor ruta 5 s innan, 1 = rad i flödet, 0 = bara stapeln

local _, ns = ...

local UNKILLED = { all = { "No kills are logged yet. What is listed comes from the game files; tactics are unknown." } }

ns.RAIDS = {
	---------------------------------------------------------------------------------------------------
	{ key = "hyjal", name = "Hyjal Summit", size = 20, map = 2981, zones = { "hyjal summit", "hyjal" },
		note = "Bandalar first, then three wings in any order, then Council of Thorns, Nythus and The Wild King.",
		bosses = {
			{ key = "bandalar", name = "Bandalar", encounter = 3337, npc = 249790, names = { "bandalar, summit guardian", "bandalar" },
				summary = "Treants every minute, roots right before a bomb on three players, and an aura that hurts everyone near him.",
				stats = "37 logged kills, fastest 2:27. Health 1.88 million.",
				signals = {
					{ key = "treants", on = "channel", gap = 20, label = "Force of Nature: his channel starts", text = "TREANTS", tip = "AoE them at once.", level = 1 },
				},
				abilities = {
					{ key = "wrath", name = "Heaven's Wrath", id = { 1250387, 1250396 }, kind = "you", level = 3, voice = "runout", you = true, act = "Run 11 yd from everyone, also from the other marked players.", src = "log",
						text = "Marks 3 players for 6 s, then hits them and everyone within about 10 yd for about 2,800 (16 logged deaths). Run 11+ yd from everyone, also from the other marked players. In the fastest kill only the marked players were hit; usually 10 players are." },
					{ key = "roots", name = "Entangling Roots", id = 1250381, kind = "dispel", level = 2, act = "Dispel the roots, a marked player first.", src = "log",
						text = "3 s cast: roots 5 players (Magic) 2.6 s before Heaven's Wrath marks. Dispel, and a rooted player who gets marked first." },
					{ key = "treants", name = "Force of Nature", id = { 1250316, 1281782 }, kind = "adds", level = 1, act = "AoE the Treants as they arrive.", src = "log",
						text = "About 7 Treants a wave (0:20, 1:21, 2:22). They hit anyone, not just tanks, and killed 15 players in the logs, mostly late. AoE them as they arrive." },
					{ key = "slash", name = "Wild Slash", id = 1250494, kind = "frontal", level = 1, roles = "tank", act = "Tank: face him away from the raid.", src = "log",
						text = "About 5,000 on the tank, first at 0:15, then every 18-22 s (5 logged deaths). Guides: a 15 yd frontal cone; 6 of 86 logged casts also hit a second or third player. Face him away from the raid." },
					{ key = "thorns", name = "Thorns Aura", id = 1330887, kind = "info", level = 0, act = "Ranged and healers 10+ yd from him. Heal the melee.", src = "log",
						text = "About 150 a tick to players close to him, nearly all of it on melee dps (guides: Nature damage for each melee hit on him): the largest damage source and 8 logged deaths. Hit players stood about 5 yd from him, the others about 19 yd. Ranged and healers stay 10+ yd away; keep the melee healed." },
				},
				tips = {
					all = { "Marked by Heaven's Wrath: run 11+ yd from everyone, also from the other marked players.",
						"Ranged and healers: behind him, more than 10 yd away (Thorns Aura)." },
					tank = { "Face him away (Wild Slash, about every 20 s). Guides: bring the Treants to the boss for cleave." },
					healer = { "Dispel Entangling Roots at once, a marked player first. Steady healing on the melee (Thorns Aura)." },
					dps = { "AoE the Treants as soon as they arrive." },
				},
				timers = {
					{ at = 14.8, text = "First Wild Slash", level = 0, roles = "tank" },
					{ at = 20.6, every = 60.7, from = "treants", after = 60.7, text = "Treants", level = 1 },
					{ at = 49.0, every = 60.7, from = "treants", after = 28.4, text = "Entangling Roots", level = 1 },
					{ at = 51.6, every = 60.7, from = "treants", after = 31.0, text = "Heaven's Wrath", tip = "Marked players: run 11 yd out.", level = 2 },
				},
			},
			{ key = "decay", name = "Ancient of Decay", encounter = 3344, npc = 250076, names = { "ancient of decay" },
				summary = "A disease on three players every 12 s that must come off fast, and waves of exploding fungi.",
				stats = "40 logged kills, 2:51-5:38 (median 3:40). Health 1.98 million.",
				signals = {
					{ key = "putrefaction", on = "channel", gap = 20, label = "Putrefaction: his channel starts", text = "PUTREFACTION", tip = "Fungi explode in 6-13 s: get 9 yd from them.", level = 2 },
				},
				abilities = {
					{ key = "mycosis", name = "Mycosis", id = { 1258747, 1258971 }, kind = "you", level = 3, voice = "runout", you = true, act = "Get it removed at once (disease or magic).", src = "log",
						text = "About 3 players every 12 s: about 600 every 1.5 s (guides: Nature damage). The top killer (107 of 197 logged deaths, most after 2:00 when it stays on). Cleanse, Cure Disease, Dispel Magic and Abolish Disease all removed it. Guides: step out of the group first, it leaves a fungus patch." },
					{ key = "spore", name = "Spore Explosion", id = 1315458, kind = "move", level = 2, act = "Stay 9 yd from every fungus.", src = "log",
						text = "About 48 fungi a wave, each exploding after a 5 s cast for about 2,700 within a few yards (39 deaths). Waves at about 0:32, 1:23, 2:15, 3:06, each together with a Mycosis cast. Players hit stood about 4 yd from a fungus: stay 9+ yd from every one." },
					{ key = "putrefaction", name = "Putrefaction", id = { 1258974, 1258973 }, kind = "move", level = 1, act = "Fungi explode 6-13 s in: get away from them.", src = "log",
						text = "8 s channel, first at about 0:26 and then every 51 s: fungi spawn from 1 s in, six a second, and explode 6-13 s after the channel starts." },
					{ key = "breath", name = "Rotting Breath", id = 1258572, kind = "frontal", level = 2, act = "Only tanks and melee near him, melee at his back.", src = "log",
						text = "First at 0:16, then every 16-22 s: about 3,000 and a 30 s debuff (guides: a 15 yd frontal, -25 % healing). 16 deaths. Hit players stood about 6 yd from him, and nearly a third of the hits landed on dps: only tanks and melee near him, melee at his back, everyone else 13+ yd away." },
					{ key = "strike", name = "Putrid Strike", id = 1258277, kind = "tank", level = 1, roles = "tank", act = "Tank hit: keep the tank topped up.", src = "log",
						text = "About 2,100 (up to 4,200) on the tank every 13 s, first at 0:08. 13 deaths." },
				},
				tips = {
					all = { "Mycosis on you: call for the dispel at once (guides: step out of the group first).",
						"Fungi up: stay 9+ yd from each one. Not a tank or melee: 13+ yd from the boss (Rotting Breath).",
						"The cheapest spots in the logs: melee at his back, ranged and healers 25-35 yd behind him." },
					healer = { "Remove Mycosis as soon as it lands (disease or magic removal both work). It kills when it is left on." },
					tank = { "Face him away. A cooldown for Rotting Breath if you stand in the cone alone. His melee killed 14 and Putrid Strike 13 in the logs." },
				},
				timers = {
					{ at = 8.1, text = "First Putrid Strike", level = 0, roles = "tank" },
					{ at = 11.4, text = "First Mycosis", level = 1 },
					{ at = 15.7, text = "First Rotting Breath", level = 0 },
					{ at = 26.5, every = 51.3, from = "putrefaction", after = 51.3, text = "Putrefaction (fungi)", level = 0 },
					{ at = 32.5, every = 51.3, from = "putrefaction", after = 6.0, text = "Spore Explosions", tip = "Stay 9 yd from every fungus.", level = 2 },
				},
			},
			{ key = "battalion", name = "Time-Lost Battalion", encounter = 3339, npc = 250081,
				names = { "time-lost battalion", "time lost battalion", "vaelorian", "basaltus", "astraea" },
				summary = "Three commanders with their own adds: Vaelorian, then Basaltus, then Astraea, and Vaelorian again.",
				stats = "36 logged kills, 4:06-7:53 (median 5:18). Health: Basaltus 881k, Vaelorian 810k, Astraea 714k.",
				abilities = {
					{ key = "boulder", name = "Boulder Toss", id = { 1291080, 1291084, 1291082, 1291088 }, kind = "move", level = 2, act = "Move away from the group as the cast starts.", src = "log",
						text = "Basaltus: the 2 s cast starts at about 0:58 and lands at 1:00, then every 19-22 s. About 3,600 on 3 players: the deadliest single ability (43 of 159 logged deaths, 32 of them at 0:56-2:00). The logs measured no safe spot; move away from the group the moment the cast starts. Guides: it flies the way he faces, so never stand in front of him." },
					{ key = "chaotic", name = "Chaotic Attack", id = 1294592, kind = "spread", level = 2, act = "Spread 12 yd.", src = "log",
						text = "Vaelorian, from 0:40 during Metamorphosis: about 1,750 every 1.7 s, on nearly everyone over a fight (14 deaths). Players hit together stood within 9 yd of each other (guides: 10 yd around random players). Spread 12 yd." },
					{ key = "bloom", name = "Arcane Bloom", id = { 1291145, 1291143, 1313321, 1313330, 1291383 }, kind = "you", level = 3, voice = "bomb", you = true, act = "Guides: run out of the group, then get dispelled.", src = "log",
						text = "Astraea, from about 1:56, every 35 s: 500-2,750 a hit (5 deaths); in the few casts measured, players hit together stood within 9 yd of each other. Guides: a Magic bomb on a player; run out, then get dispelled." },
					{ key = "brand", name = "Chaos Brand", id = 1290793, kind = "you", level = 3, voice = "marked", you = true, act = "Guides: carry it out of the group.", src = "log",
						text = "Vaelorian, at 0:08 and every 22 s: an 8 s debuff, on the tank in the logs. Guides: it leaves Fel Fire where you stand, so carry it out of the group." },
					{ key = "felfire", name = "Fel Fire", id = 1313148, kind = "move", level = 1, act = "Only Vaelorian's tank within 5 yd of him.", src = "log",
						text = "Vaelorian: about 780 every 3 s to everyone within 5 yd of him. Only his tank stands close; leave the fire." },
					{ key = "kindling", name = "Fel Kindling", id = 1290729, kind = "dispel", level = 2, act = "Dispel it.", src = "log",
						text = "Vaelorian, 1.5 s cast at 0:13 (and when he returns): a Magic debuff on players far away that burns them and those within 9 yd. Dispel." },
					{ key = "meta", name = "Metamorphosis", id = 1291019, kind = "phase", level = 1, act = "Chaotic Attack in 5 s: spread 12 yd.", src = "log",
						text = "Vaelorian, 3 s cast at about 0:35 and again when he returns: Chaotic Attack starts 5 s later." },
					{ key = "curse", name = "Curse of the Mountain", id = { 1313152, 1313153 }, kind = "dispel", level = 1, act = "Decurse Basaltus' tank.", src = "log",
						text = "Basaltus, from 0:47, every 15 s, on his tank. Guides: a 10 s root with damage. Decurse; fewer than half were removed in the logs." },
					{ key = "wave", name = "Avalanche Wave", id = 1291107, kind = "raid", level = 1, act = "Raid damage: healing cooldown.", src = "log",
						text = "Basaltus, 4 s cast at about 1:11 and 1:40: about 540, then about 830, to all 20 players (guides: with a knock-up)." },
					{ key = "rend", name = "Phasic Rend", id = 1291146, kind = "tank", level = 1, act = "Tank and raid damage: heal through it.", src = "log",
						text = "Astraea: about 750 on her tank every 8 s from 1:51, and from 2:00 a raid version of about 1,260 every 18 s. 8 deaths." },
					{ key = "aegis", name = "Prismatic Aegis", id = { 1291148, 1291149 }, kind = "burn", level = 2, act = "Guides: break the shield fast.", src = "log",
						text = "Astraea, from about 2:16, every 47 s: about 2,450 on players far from her while it is up (24 deaths, 10 of them in one kill, most at 4:50-5:05). Guides: a 100k shield with slowing orbs; break it fast." },
					{ key = "adds", name = "Battalion adds", kind = "adds", level = 1, act = "Tank the adds; kill them.", src = "log",
						text = "Huntress (Glaive, about 525 to everyone near her) and Archers with Vaelorian; a Druid of the Claw and Treant Saplings at about 1:26; a Dryad (Poison Spear) at about 2:26. Melee, theirs and the commanders', killed 46 players, more than any ability (Vaelorian 16, Basaltus 15)." },
				},
				tips = {
					all = { "Vaelorian stops at about 0:43-1:03 and returns at 2:25-3:51 (2:42 in the fastest kill); Basaltus joins at 0:42, Astraea at about 1:50.",
						"Spread 12 yd from 0:40 (Chaotic Attack). Boulder Toss (from 0:58): away from the group when the cast starts; guides: never in front of Basaltus." },
					healer = { "Dispel Fel Kindling (0:13); decurse Curse of the Mountain. Guides: dispel Arcane Bloom once its carrier is out of the group. Raid cooldowns for Avalanche Wave (1:11, 1:40) and the raid Phasic Rend from 2:00." },
					dps = { "Guides: break Astraea's Prismatic Aegis fast. In the logs it hits the players farthest from her while it is up." },
					tank = { "Tank each commander away from the raid; only you stand within 5 yd of Vaelorian (Fel Fire)." },
				},
				timers = {
					{ at = 8.5, text = "First Chaos Brand", level = 0 },
					{ at = 13.6, text = "Fel Kindling: dispel", level = 1, roles = "healer" },
					{ at = 39.7, text = "Chaotic Attack", tip = "Spread 12 yd.", level = 2 },
					{ at = 47.9, text = "Basaltus: first curse", level = 0, roles = "healer" },
					{ at = 60.5, text = "First Boulder Toss", tip = "Away from the group. Guides: never in front of Basaltus.", level = 2 },
					{ at = 71.8, text = "Avalanche Wave", level = 1 },
				},
			},
			{ key = "sylvestris", name = "Sylvestris Dusksong", encounter = 3340, npc = 257638,
				names = { "sylvestris and stormwraith", "sylvestris dusksong", "sylvestris", "stormwraith" },
				summary = "A huntress who shoots a player every second and a Stormwraith that curses eight players at a time. Both go down together.",
				stats = "39 logged kills, 3:42-5:43 (median 4:35). Health 2.83 million each (guides: shared).",
				abilities = {
					{ key = "ruination", name = "Ruination", id = 1272973, kind = "you", level = 3, voice = "curse", you = true, act = "Decurse within 10 s.", src = "log",
						text = "Stormwraith, from about 1:09, every 24 s: a curse on about 8 players that does about 5,400 after 10 s (14 deaths). Decurse within 10 s (92 % were removed within 4 s in the logs; every kill without deaths removed them all)." },
					{ key = "shoot", name = "Shoot", kind = "raid", level = 1, roles = "healer", act = "Constant healing on single players.", src = "log",
						text = "Sylvestris: about 855 on one player every 1.2 s while she is active (she stops at about 0:52-1:08 and is back at 1:43-2:02); 40 % of the shots hit tanks. The top killer (76 of 202 logged deaths): the longer the fight, the more it kills." },
					{ key = "grace", name = "Elune's Grace", id = 1272794, kind = "phase", level = 2, act = "Guides: hit the one without Elune's Grace.", src = "log",
						text = "At about 78 % (0:52-1:03) Sylvestris stops and Stormwraith takes over; she returns at about 1:52 and both fight to the end (12 s before the end of the best kill they stood at 1.0 % and 0.4 %; guides: they share one health pool). Guides: the one with Elune's Grace takes 99 % less damage, so hit the other." },
					{ key = "arrows", name = "Rain of Arrows", id = 1272606, kind = "move", level = 2, act = "Move out.", src = "log",
						text = "From about 0:25, about every 20 s: about 1,150 a hit (27 deaths). Guides: a ground area where a random player stands; move out." },
					{ key = "leap", name = "Storm Leap", id = { 1272962, 1272959 }, kind = "spread", level = 1, act = "Heal those near Stormwraith.", src = "log",
						text = "Stormwraith, every 16 s from about 1:08: about 2,800 to those within about 6 yd of it, 4-5 players a leap, and a 10 s debuff that no dispel removed in the logs (22 deaths). Guides: it leaps to a player and slows within 10 yd." },
					{ key = "ricochet", name = "Ricochet", id = 1272758, kind = "spread", level = 1, act = "Ranged 10+ yd from her.", src = "log",
						text = "2 s cast at 0:13, then every 8-12 s while she is active: about 1,300 on 5-6 players close to her (10 deaths). The largest damage source in the fight. Ranged stay 10+ yd from her." },
					{ key = "shot", name = "Charged Shot", id = 1272771, kind = "tank", level = 2, act = "Big hit on one player: heal or use a cooldown.", src = "log",
						text = "4 s cast: the first lands at 0:18, then one every 15-20 s while she is active. About 2,800 on one player, a tank only half the time (16 deaths)." },
					{ key = "rupture", name = "Rupture", id = 1272982, kind = "tank", level = 1, roles = "tank", act = "One tank keeps Stormwraith.", src = "log",
						text = "Stormwraith, from about 1:07: a 10 s bleed on its tank every 11 s (about 285 a tick; 5 deaths). One tank keeps the wraith." },
					{ key = "aura", name = "Lightning Aura", id = 1307007, kind = "raid", level = 0, act = "Raid damage near Stormwraith.", src = "log",
						text = "Stormwraith, from about 1:52 (it marks the second Sylvestris returns): about 160 to 15 players every 2.5 s, those within about 5 yd of it. 9 deaths." },
				},
				tips = {
					all = { "Ranged: 10+ yd from Sylvestris (Shoot and Ricochet land near her). Move out of Rain of Arrows.",
						"The fight punishes length: every extra minute is about 40 more shots into the raid." },
					healer = { "Decurse Ruination within 10 s (from about 1:09, every 24 s, 8 players at a time)." },
					tank = { "One tank on Sylvestris, one on Stormwraith (from about 1:00)." },
					dps = { "Guides: swap to the one without Elune's Grace." },
				},
				timers = {
					{ at = 12.8, text = "First Ricochet", level = 0 },
					{ at = 18.5, text = "First Charged Shot", level = 0 },
					{ at = 55, text = "Stormwraith (at about 78 %)", level = 1 },
					{ at = 68.7, text = "First Ruination: decurse", level = 1 },
				},
			},
			{ key = "gloomlurker", name = "Old Gloomlurker", encounter = 3338, npc = 250070, names = { "old gloomlurker", "gloomlurker" },
				summary = "Fog fight. Every Mist-Forgotten Horror must die fast: each one alive damages the whole raid every 2 s.",
				stats = "37 logged kills, fastest 1:54. Health 1.43 million; a Horror has 75k.",
				abilities = {
					{ key = "horror", name = "Beseech the Mists", id = { 1315307, 1271868 }, kind = "adds", level = 2, act = "Dps: switch to the Horror at once.", src = "log",
						text = "3 s cast, then a Mist-Forgotten Horror (0:33, 1:17, 2:01, 2:44). Each one alive does 250-310 to all 20 players every 2 s (Writhing Agony): 54 of 93 logged deaths. A group of 5 dps switches at once; clean kills had each Horror dead within 48 s." },
					{ key = "fog", name = "Renewing Fog", id = 1289927, kind = "info", level = 1, act = "Guides: fight Horrors away from the boss.", src = "log",
						text = "The boss casts it on a Horror. Guides: it heals adds near him 10 % per second, so fight Horrors away from the boss." },
					{ key = "wail", name = "Gruesome Wail", id = 1271848, kind = "raid", level = 1, act = "Raid damage: heal up.", src = "log",
						text = "About 1,400 to all 20 players at any range (guides: Physical), first at 0:17 and then irregularly (16-36 s apart). 19 deaths." },
					{ key = "blow", name = "Mournful Blow", id = 1306438, kind = "tank", level = 2, roles = "tank", act = "Guides: knockback and threat wipe; taunt.", src = "log",
						text = "About 3,000 on the tank at 0:35 and every 35 s. Guides: knockback and a threat wipe. In the logs one tank took every hit, so have a taunt ready rather than a swap." },
					{ key = "foglurker", name = "Foglurker", kind = "adds", level = 1, roles = "tank", act = "Off-tank the Foglurker.", src = "log",
						text = "An add that arrives at about 0:07 and lives all fight; its melee is spread over the raid unless a tank holds it." },
				},
				tips = {
					all = { "Guides: the fog limits your sight to about 30 yd, and leaving the water resets the fight.",
						"Killing each Horror fast matters more than boss damage: kills with 6+ deaths all left a Horror alive for 86-112 s." },
					tank = { "Hold threat before the dps go all in: 5 players died to boss melee in the first 11 s. Off-tank the Foglurker; taunt after Mournful Blow." },
					dps = { "Horror up: your group kills it immediately, and not next to the boss." },
					healer = { "Raid healing from 0:33 on. The worst is after 2:00 if two or three Horrors live." },
				},
				timers = {
					{ at = 17.0, text = "First Gruesome Wail", level = 0, roles = "healer" },
					{ at = 33.3, every = 43.7, text = "Horror", tip = "Kill it at once, away from the boss.", level = 2 },
					{ at = 35.2, every = 35.2, text = "Mournful Blow", level = 1, roles = "tank" },
				},
			},
			{ key = "gharalis", name = "Gharalis the Abyssal", encounter = 3345, npc = 250075, names = { "gharalis the abyssal", "gharalis" },
				summary = "Kill the husk, then Kathris' ghost that comes out of it; she goes back in and he rises again at 80-100 % health.",
				stats = "39 logged kills, fastest 1:33, with the revive 2:18-3:54 (median 2:50). Health: Gharalis 600k, the ghost 619k.",
				signals = {
					{ key = "spit", on = "done", min = 2.5, max = 3.5, gap = 5, label = "Rotting Spit: a cast that ends after 3 s (Boiling Scream takes 2 s)" },
					{ key = "out", on = "untargetable", ability = "ghost", label = "The ghost is out: he can no longer be attacked", text = "KATHRIS' GHOST IS OUT", tip = "Tank her. Kill her.", level = 2 },
					{ key = "back", on = "return", ability = "possession", label = "He is back: the first cast after the ghost", text = "GHARALIS IS BACK", tip = "Boiling Scream in a few seconds.", level = 1 },
				},
				abilities = {
					{ key = "miasma", name = "Reeking Miasma", id = { 1298627, 1298630 }, kind = "you", level = 3, voice = "away", you = true, act = "Get away from other players.", src = "log",
						text = "3 players for 5-8 s (first at 0:14, then every 17-23 s): about 300 every 1.5 s to you and everyone near you (10 deaths). Get away from other players. Guides: Nature damage, not dispellable, it also slows, and the water washes it off. Stops at about 16 %." },
					{ key = "ghost", name = "Kathris (ghost)", kind = "adds", level = 2, act = "Tank Kathris; kill her.", src = "log",
						text = "At about 1 % Gharalis becomes untargetable and Kathris' ghost comes out. Her melee (about 2,200 a hit) killed 31 players in 39 logged kills. In the logs she hits a little from the first seconds (19 of those deaths at 0:08-1:04), most at 1:00-1:40, and again at about 2:20-3:00 (12 deaths at 2:17-2:51; guides: she returns at about 40 % of his second health bar, casts Piercing Wail and flees). A tank picks her up every time she is out; kill her." },
					{ key = "possession", name = "Unstable Possession", id = 1287664, kind = "phase", level = 2, act = "He is back at 80-100 % health: burn again.", src = "log",
						text = "Killing the ghost sends her back in, once a fight: Gharalis revives at 80-100 % health (seen at 1:23-1:43) and the fight runs about a minute more. Two logged kills ended before it." },
					{ key = "scream", name = "Boiling Scream", id = 1263086, kind = "raid", level = 2, act = "30 s of raid damage: healing cooldown.", src = "log",
						text = "2 s cast: about 890 to everyone at any range, then 200-230 every 2 s for 30 s (guides: not dispellable). About four a fight: first at 0:14, then irregular (0:51, 1:31 and 2:04 in one kill), and a few seconds after he revives. 28 deaths, 16 of them after 2:04." },
					{ key = "spit", name = "Rotting Spit", id = { 1263726, 1263733, 1263738 }, kind = "move", level = 2, act = "Do not stack on the target; leave pools.", src = "log",
						text = "3 s cast every 18 s (lands 0:11): about 1,900 on the target and those within about 10 yd (3 players as a rule, up to 11; 13 deaths), then small hits. Guides: it leaves acid pools for 40 s. Do not stack on the target; leave pools. Stops at about 16 %." },
					{ key = "bite", name = "Vicious Bite", id = 1263129, kind = "tank", level = 2, roles = "tank", act = "Tank cooldown; no swap needed.", src = "log",
						text = "On the tank at 0:20 and 0:40, then about every 22 s, with a 20 s debuff (guides: a bleed). 8 deaths. The debuff never stacked in 40 logs, so a cooldown is enough; no swap. Stops at about 28 %." },
					{ key = "wail", name = "Piercing Wail", id = 1287735, kind = "raid", level = 1, act = "An 8 s debuff on the raid (guides: a stun).", src = "log",
						text = "The ghost, once: an 8 s debuff on all 20 players (guides: a stun)." },
					{ key = "boil", name = "Boiling Water", id = 1328846, kind = "move", level = 2, act = "Guides: get out of the water when it bubbles.", src = "log",
						text = "About 2,000 a hit, logged as damage the players do to themselves (7 deaths); the logs do not show what causes it. Guides: the water starts to boil and hurts anyone standing in it; get out when it bubbles." },
				},
				tips = {
					all = { "Reeking Miasma on you: away from everyone. Do not stack on the Rotting Spit target; stay out of pools and boiling water.",
						"Guides: before the pull, three pearls from the water go on the stands (a carried pearl lasts about a minute)." },
					tank = { "Cooldown on Vicious Bite (0:20, 0:40, then about every 22 s). Pick Kathris up every time she is out: when he goes down, and again in his second health bar." },
					healer = { "Boiling Scream about four times a fight (0:14, and one a few seconds after the revive): 30 s of raid damage each time, overlapping. Deaths pile up in the second health bar." },
					dps = { "Kill the ghost fast when she is out; after the revive, burn him again." },
				},
				timers = {
					{ at = 11.4, every = 18.2, from = "spit", after = 17.6, halt = "out", text = "Rotting Spit", level = 0 },
					{ at = 14.0, halt = "out", text = "Boiling Scream", level = 1 },
					{ at = 14.4, halt = "out", text = "First Reeking Miasma", level = 0 },
					{ at = { 20.5, 39.9 }, halt = "out", text = "Vicious Bite", level = 1, roles = "tank" },
					{ from = "back", after = 6.2, halt = "out", text = "Boiling Scream", level = 1 },
				},
			},
			{ key = "kathris", name = "Kathris the Haunted", encounter = 3346, npc = 250077, names = { "kathris the haunted", "kathris" },
				summary = "Interrupt every Shriek. Each Soul Tether spawns a wave of souls that must die fast: souls left alive cast Malady, which wipes the raid.",
				stats = "39 logged kills, fastest 2:28. Health 4.49 million, but she starts at about 40 %. A Fragmented Soul has 34k.",
				signals = {
					{ key = "tether", on = "long", at = 2.3, gap = 30, label = "Soul Tether: a cast still running after 2.3 s (her other casts end by 2.0 s)", text = "SOUL TETHER", tip = "Marked players out together. Souls in 6 s.", level = 2 },
				},
				abilities = {
					{ key = "rip", name = "Soul Rip", id = { 1269555, 1269557, 1286298, 1286299 }, kind = "you", level = 3, voice = "marked", you = true, act = "Guides: marked players run out together; leave the puddle.", src = "log",
						text = "With each Soul Tether: 5, then 8, then 10 players are marked for 5 s, take about 1,800, and a Fragmented Soul spawns from each. Guides: you are stunned and leave a puddle; marked players run out together to one side, then step out of it." },
					{ key = "tether", name = "Soul Tether", id = 1270498, kind = "adds", level = 2, act = "Souls in 8 s: AoE them down fast.", src = "log",
						text = "At about 31 %, 21 % and 10 % of her health (0:37-0:49, 1:35-2:02, 2:35-3:13): 3 s cast, then a 30 s channel. The souls spawn 8 s after the cast starts. AoE each wave down within 20 s." },
					{ key = "malady", name = "Malady", id = 1270427, kind = "raid", level = 2, act = "Kill every soul. Healing cooldowns.", src = "log",
						text = "Cast by souls left alive: 8-25 s after their wave spawned in the logs (20 s as a rule), and at the latest when the Soul Tether channel ends, 33 s after its cast started. 26 times of 30 it came from the third wave. Stacking damage on the raid every 1.2 s that killed up to 17 players in one second: 227 of 293 logged deaths." },
					{ key = "shriek", name = "Shriek", id = 1269546, kind = "interrupt", level = 2, act = "Interrupt.", src = "log",
						text = "2 s cast, first at 0:07, then every 7-15 s (about 7 a fight). 98 % were interrupted in the logs; one that lands does about 3,500 to 5 players (8 deaths; guides: and a 6 s spell lockout). Interrupt every one." },
					{ key = "bolt", name = "Shrouding Bolt", id = 1269404, kind = "tank", level = 2, act = "Melee at her side. Guides: tanks swap.", src = "log",
						text = "1.5 s cast at 0:06, then about every 42 s: hits her target and those standing within a few yards of them (3 players as a rule; 16 deaths). Guides: the next bolt does double damage for 25 s, so tanks swap. Melee stand at her side, not in front." },
					{ key = "mind", name = "Tortured Mind", id = 1289435, kind = "raid", level = 1, roles = "healer", act = "Heal the 7 players hit.", src = "log",
						text = "About 1,700 to 7 players at 0:16 and about every 70 s, plus a curse. The damage is instant: decursing prevented nothing in the logs. 15 deaths." },
					{ key = "haunt", name = "Haunt", id = 1269872, kind = "raid", level = 0, roles = "healer", act = "5 s of damage on half the raid.", src = "log",
						text = "1.5 s cast at 0:25, about every 53 s: about 540 a second for 5 s on 10 players." },
					{ key = "vent", name = "Shadow Vent", id = 1289433, kind = "raid", level = 0, roles = "healer", act = "Spot-heal the player hit.", src = "log",
						text = "Once souls are out: about 650 on a random player every 2 s." },
					{ key = "fear", name = "Aura of Fear", id = 1294620, kind = "fear", level = 1, act = "Tremor Totem, Fear Ward. Ranged 23+ yd from her.", src = "log",
						text = "With each Soul Tether and several times during its channel: it hit players about 12 yd from her, the others stood about 25 yd away. Guides: a 3 s fear. Tremor Totem, Fear Ward; ranged and healers 23+ yd from her." },
				},
				tips = {
					all = { "Marked by Soul Rip: run out with the other marked players to one side, then leave the puddle.",
						"Souls up: everyone kills them, within 20 s. Souls left alive cast Malady 8-25 s after they spawn; the third wave is the one that does it." },
					tank = { "Swap after every Shrouding Bolt (guides). Keep her faced away from the melee." },
					dps = { "Interrupt every Shriek: the first at 0:07, then one every 7-15 s, so set a rotation. AoE the souls the moment they spawn." },
					healer = { "Cooldowns for Tortured Mind (0:16, then about every 70 s) and the 20 s after each soul wave." },
				},
				timers = {
					{ at = 6.5, text = "First Shrouding Bolt", level = 0 },
					{ at = 7.3, text = "First Shriek: interrupt", level = 1 },
					{ at = 15.8, text = "First Tortured Mind", level = 1, roles = "healer" },
					{ at = 25.1, text = "First Haunt", level = 0, roles = "healer" },
					{ from = "tether", after = 5.7, text = "Souls spawn", tip = "AoE them down within 20 s.", level = 2 },
					{ from = "tether", after = 30.7, text = "Tether ends: Malady", tip = "Any soul still alive casts Malady; some do it earlier.", level = 1 },
				},
			},
			{ key = "anara", name = "Anara Chillwind", encounter = 3341, npc = 249787,
				names = { "priestess of the eclipse", "anara chillwind", "anara" },
				summary = "A race: at 2:21 on the clock Singularity starts and the raid dies. Before that: marks, Starfall and two big blasts near her.",
				stats = "36 logged kills; only 3 ended before Singularity (2:10-2:17). Health 1.61 million.",
				abilities = {
					{ key = "singularity", name = "Singularity", id = { 1293989, 1293991 }, kind = "raid", level = 2, act = "Kill her now. Do not stand stacked.", src = "log",
						text = "At 2:21 on the clock, whatever her health: about 320 to 19 players every 1.5 s, unavoidable. 296 of 338 logged deaths came after it. Kill her before 2:21." },
					{ key = "venting", name = "Lunar Venting / Umbral Venting", kind = "move", level = 2, act = "Ranged and healers: 20 yd from her.", src = "log",
						text = "Lunar at 0:16 (about 2,300; again at about 0:48 in half the fights), Umbral at 1:37 and about 1:55 (about 2,000): everyone within 17 yd of her, 15 players in a typical kill. Ranged and healers 20+ yd away at those moments. Lunar Venting returns at about 2:38, after Singularity has started: all its 32 deaths came there." },
					{ key = "lunar", name = "Lunar Mark", id = 1271351, kind = "you", level = 3, voice = "runout", you = true, act = "Guides: step out of the group.", src = "log",
						text = "6 players, first at 0:08, every 22 s until about 1:02, and again after 2:21: about 820 a second for about 3 s (dispelling did not shorten it in the logs). 57 deaths, 55 of them after 2:21. Guides: it drops a slowing star where you stand, so step out of the group." },
					{ key = "umbral", name = "Umbral Mark", id = 1271352, kind = "you", level = 3, voice = "runout", you = true, act = "Out of the group. Never touch the void.", src = "log",
						text = "From 1:23, every 32 s: about 1,700, aimed at players far from her, and it leaves an Umbral Void whose Umbral Collapse does about 520 a tick to everyone near it (19 deaths). Get out of the group; never touch the void (guides: it pulls you in and kills)." },
					{ key = "starfall", name = "Starfall", id = 1286114, kind = "spread", level = 2, act = "Move off your spot when the cast ends.", src = "log",
						text = "2.5 s cast that ends at 0:18, 0:36 and 0:55 (and again at about 2:43): 3 s later about 4,900 where about 3 random players stood (guides: within 3 yd of each spot). Move off your spot when the cast ends; no position avoids being picked. 34 deaths, 21 of them after 2:21." },
					{ key = "fire", name = "Lunar Fire / Umbral Fire", id = { 1270650, 1270651 }, kind = "you", level = 3, voice = "marked", you = true, roles = "tank", act = "Guides: step away from the melee or get dispelled.", src = "log",
						text = "On the tank: about 2,200 (Lunar, 0:12, about three a fight) or 2,000 (Umbral, 1:32 and 2:04) and a short Magic debuff. Guides: it explodes around you when it runs out, so step away from the melee or get it dispelled." },
					{ key = "expulsion", name = "Lunar Expulsion / Umbral Expulsion", kind = "info", level = 1, act = "Heal the melee.", src = "log",
						text = "About 3,000 on up to 3 players standing close to her (hit players stood about 6 yd from her): Lunar at 0:19 and 0:49, Umbral at about 1:41. Melee and their healers take it. Lunar Expulsion returns at about 2:36 and killed 30, 27 of them after 2:21." },
					{ key = "star", name = "Collapsing Star", id = 1271357, kind = "move", level = 1, act = "Do not stand on the star.", src = "log",
						text = "A star (guides: left where a Lunar Mark ends), from about 0:09: about 390 a tick to everyone within a few yards of it (7 deaths). Do not stand on it." },
					{ key = "cascade", name = "Lunar Cascade", id = 1288388, kind = "raid", level = 1, act = "Three raid hits: healing cooldown.", src = "log",
						text = "Cast at 1:05: three hits of about 1,700 on 16 players, 3 s apart (1:09, 1:12, 1:15). 5 deaths. Guides: with a knockback." },
					{ key = "gravity", name = "Gravity Well", kind = "spread", level = 2, act = "Do not stand stacked.", src = "log",
						text = "First damage at about 2:32 (1:31-2:48 in the logs): about 2,400 on players standing stacked, 5 a cast; those hit stood within about 2 yd of each other. 48 deaths, 47 of them after 2:21. Do not stack once Singularity has started." },
					{ key = "bulwark", name = "Astral Bulwark", id = 1271632, kind = "info", level = 0, roles = "dps", act = "Her Umbral half starts.", src = "log",
						text = "2 s cast at 1:02, at about 60 % health: the change to her Umbral half. Guides: Physical damage is absorbed and drains her mana instead." },
				},
				tips = {
					all = { "Kill her before 2:21: Singularity cannot be avoided and nearly every death comes after it.",
						"Ranged and healers 20+ yd from her at 0:16 and 1:37 (Venting). Starfall: move off your spot when the cast ends (guides: stand 3+ yd apart).",
						"A mark on you: out of the group. Never touch an Umbral Void." },
					healer = { "Raid cooldowns at 0:16, 1:09-1:15 (Lunar Cascade, three hits), 1:37, and from 2:21 on. Starfall lands on about 3 players at 0:21, 0:39 and 0:58." },
					tank = { "Cooldown for Lunar Fire (0:12) and Umbral Fire (1:32)." },
					dps = { "This is a dps race to 2:21. After it, do not stand stacked (Gravity Well)." },
				},
				timers = {
					{ at = 7.5, every = 21.9, stop = 62, text = "Lunar Mark", level = 1 },
					{ at = 12.3, text = "First Lunar Fire", level = 0, roles = "tank" },
					{ at = 16.4, text = "Lunar Venting", tip = "Be 20 yd from her.", level = 2 },
					{ at = { 21.2, 39.4, 57.6 }, text = "Starfall lands", tip = "Move off your spot.", level = 1 },
					{ at = 69.3, text = "Lunar Cascade (3 hits)", level = 1 },
					{ at = 82.7, every = 31.6, stop = 140, text = "Umbral Mark", level = 1 },
					{ at = { 92.4, 124.0 }, text = "Umbral Fire", level = 0, roles = "tank" },
					{ at = 96.7, text = "Umbral Venting", tip = "Be 20 yd from her.", level = 2 },
					{ at = 141.5, text = "SINGULARITY", tip = "Kill her now. Do not stand stacked.", level = 2 },
				},
			},
			{ key = "minderel", name = "Elder Minderel", encounter = 3342, npc = 253861,
				names = { "the restoration of ala'ro", "restoration of ala'ro", "restoration of alaro", "elder minderel", "minderel", "ala'ro" },
				summary = "Phase 1: two Huntresses and waves of adds while healers heal Ala'ro. Phase 2: Minderel, with Moonfire on seven players every 23 s.",
				stats = "33 logged kills, 4:47-12:04 (median 6:05); phase 1 took 1:53-7:56. Health: Minderel 1.59 million, each Huntress 314k.",
				abilities = {
					{ key = "moonfire", name = "Moonfire", id = 1331079, kind = "raid", level = 2, act = "Raid cooldown: 7 players take 7,200 each.", src = "log",
						text = "Phase 2, every 23 s, starting 13 s after the first Crystallize: 7 players take about 1,450 every 3 s for 12 s (7,200 each). It cannot be avoided and was almost never dispelled. 96 of 154 logged deaths: raid cooldowns on each one." },
					{ key = "affliction", name = "Prismatic Affliction", id = 1286043, kind = "dispel", level = 2, roles = "healer", act = "Cure Bloom first, then Wither, then Enfeeble.", src = "log",
						text = "Phase 2, 2 s cast about every 47 s: puts Bloom (poison), Wither (disease) and Enfeeble (curse) on players. Remove Bloom first, then Wither, then Enfeeble." },
					{ key = "bloom", name = "Bloom", id = 1288559, kind = "dispel", level = 2, roles = "healer", act = "Cure the poison first.", src = "log",
						text = "Poison from Prismatic Affliction, on about 8 players: about 680 a second for up to 30 s (8 deaths). Cure it first; fewer than half were removed in the logs." },
					{ key = "enfeeble", name = "Enfeeble", id = { 1290040, 1288558 }, kind = "dispel", level = 1, roles = "healer", act = "Decurse.", src = "log",
						text = "Curse from Prismatic Affliction (guides: about 3,400-3,800 Shadow after 10 s). Decurse; only a quarter were removed in the logs. Late in two long fights an Enfeeble also hit the tank for about 3,400." },
					{ key = "wither", name = "Wither", id = 1288560, kind = "dispel", level = 1, roles = "healer", act = "Cure the disease after Bloom.", src = "log",
						text = "Disease from Prismatic Affliction (guides: a 30 % slow for 10 s). Cure it after Bloom." },
					{ key = "rage", name = "Lunar Rage", id = 1306794, kind = "move", level = 2, act = "Guides: move 12 yd away.", src = "log",
						text = "Huntress, 5 s cast: the first starts at about 0:26 and lands at 0:31 (0:23-1:05 in the logs). About 2,200 on about 2 players (3 deaths). Guides: Arcane damage within 12 yd, then more every second; move 12+ yd away." },
					{ key = "glaive", name = "Glaive", id = 1288471, kind = "info", level = 1, act = "Stay 6+ yd from the Huntresses unless you melee them.", src = "log",
						text = "Huntresses, from 0:05: about 600 to everyone within 5 yd of them every 2.4 s. Only their tank and melee stand that close; everyone else 6+ yd away." },
					{ key = "beam", name = "Lucent Beam", id = { 1300821, 1288490 }, kind = "info", level = 1, roles = "healer", act = "Heal the far player hit. Guides: dispel.", src = "log",
						text = "Huntresses, from 0:17, each of them about every 31-43 s: about 1,000 on a player far from them (those hit stood about 34 yd away) and a short debuff. Guides: a Magic damage-over-time; dispel." },
					{ key = "berserk", name = "Berserk", kind = "tank", level = 2, act = "Guides: stun or kite the Druid of the Claw.", src = "log",
						text = "Druid of the Claw, first at about 1:11, about every 59 s. Guides: +500 % damage for 10 s, so stun or kite it. Its melee killed 14 players." },
					{ key = "adds", name = "Phase 1 adds", id = 1307882, kind = "adds", level = 1, act = "Tank and kill the adds fast.", src = "log",
						text = "Blackthorne Sentinels from 0:25 (about 30 a fight), a Druid of the Talon (Debilitate, an 11 s debuff every 30 s) and a Druid of the Claw. Add melee killed 38 players: at least two tanks." },
					{ key = "crystallize", name = "Crystallize", id = 1293889, kind = "burn", level = 2, act = "Phase 2. Guides: he is stunned 10 s; burn.", src = "log",
						text = "Starts phase 2 (seen at 1:41-7:43), then about every 45 s. Guides: Minderel is stunned 10 s and takes 25 % more Fire damage. Burn." },
					{ key = "cyclone", name = "Cyclone", id = 1289916, kind = "frontal", level = 2, act = "Guides: watch where he faces; step aside.", src = "log",
						text = "Phase 2, 2 s cast every 23 s (about 9 a fight). Guides: it travels the way he faces and back, tossing players (6 s stun, -75 % healing). Watch his facing." },
					{ key = "faerie", name = "Faerie Fire", id = 1288561, kind = "tank", level = 1, roles = "tank", act = "Guides: tanks swap.", src = "log",
						text = "Phase 2, every 31 s. Guides: armor and resistances down for 25 s; swap." },
				},
				tips = {
					all = { "Phase 1 decides the fight: Minderel stays at 100 % until it ends, and it took 2 to 8 minutes in the logs. Kill the Huntresses and adds fast.",
						"Guides: Minderel takes 99 % less damage until Ala'ro is healed to full, and adds that reach the water reset the fight." },
					healer = { "Guides: heal Ala'ro to full. Phase 2: raid cooldowns on Moonfire (every 23 s); after Prismatic Affliction cure Bloom first." },
					tank = { "At least two tanks: Huntresses, Sentinels, the Druid of the Claw and the Elder all melee. Do not stand still for a berserking Druid of the Claw." },
					dps = { "Stay 6+ yd from the Huntresses unless you are melee on them (Glaive)." },
				},
				timers = {
					{ at = 16.9, text = "Lucent Beam starts", level = 0, roles = "healer" },
					{ at = 24.6, text = "Sentinels (adds)", level = 1 },
					{ at = 71.1, text = "First Berserk (Claw)", level = 1, roles = "tank" },
				},
			},
			{ key = "stillwind", name = "Tracker Stillwind", encounter = 3343, npc = 250074, names = { "tracker stillwind", "stillwind" },
				summary = "Fire and frost stances every 46 s, 8,700 damage over 15 s on six players at a time, traps, a wind, and an enrage at 15 %.",
				stats = "25 logged kills, fastest 3:25. Health 2.31 million.",
				abilities = {
					{ key = "barb", name = "Serrated Barb", id = 1287976, kind = "you", level = 3, voice = "marked", you = true, act = "Personal cooldown; call for healing.", src = "log",
						text = "6 players wherever they stand, first at 0:11, then about every 32 s (in the fastest kill every 21 s from 1:11 on): about 2,700, then 1,200 every 3 s for 15 s, 8,700 in all. Nobody removed it in the logs: it ran its full 15 s. The top killer (45 of 125 logged deaths): use a personal cooldown and get healed." },
					{ key = "enrage", name = "Enrage", id = 1288972, kind = "burn", level = 2, act = "Kill him fast: use every cooldown now.", src = "log",
						text = "When he reaches about 15 % health (2:55-3:56 in the logs). The kill followed within 30-38 s in 21 of 25 kills; the slower ones lost 8-19 players. Save cooldowns for it." },
					{ key = "wind", name = "Howling Wind", id = 1285990, kind = "move", level = 2, act = "Stand so the push keeps you on the platform.", src = "log",
						text = "Frost stance only, 3 s cast: it lands 14 s and 43 s into each frost stance (1:00, 1:29, then 2:32, 3:01). Guides: a light push, then a heavy one; being blown off the platform kills. Stand so the push carries you across the platform, and not into a trap." },
					{ key = "arrow", name = "Freezing Arrow", id = 1288850, kind = "move", level = 2, act = "Move off the spot; 7 yd from the target.", src = "log",
						text = "Frost stance only: the first 7-11 s into the stance (about 0:55), then 17-21 s apart, three a stance. Aimed at one player, then about 1,000 within 6 yd. Guides: it leaves a trap that arms after 3 s. Move off the spot; keep 7 yd from the targeted player." },
					{ key = "trap", name = "Freezing Trap", id = 1294444, kind = "move", level = 1, act = "Walk around the traps.", src = "log",
						text = "About 5 traps a fight from 1:02: about 1,900 when one is triggered, then 170 a tick (7 deaths). Guides: a 6 s freeze, then a slowing ice patch; traps stay all fight. Walk around them." },
					{ key = "multi", name = "Multi-Shot", id = { 1288961, 1293958 }, kind = "spread", level = 2, act = "Ranged 8+ yd apart.", src = "log",
						text = "First at 0:11, then about every 21 s (in the fastest kill only during fire stance): about 1,150 on a player far from him and everyone within 7.5 yd of them (17 deaths). Guides: he channels a cone at them for 4 s. Ranged stay 8+ yd apart." },
					{ key = "blade", name = "Burning Blade (fire stance)", id = { 1294270, 1294269 }, kind = "frontal", level = 2, act = "Melee behind him, never in front.", src = "log",
						text = "Fiery Armaments (his fire stance) at 0:00-0:46, 1:32-2:18, 3:04-3:50, to the tenth of a second: Burning Blade does about 2,900 to those within about 5 yd of him, one player as a rule and up to 9 (19 deaths). The spot in front of him costs three times as much as behind: melee behind him, never in front." },
					{ key = "chilling", name = "Chilling Blade (frost stance)", id = { 1294274, 1294273 }, kind = "tank", level = 1, roles = "tank", act = "Frost stance: wind, arrows and Pierce Armor come now.", src = "log",
						text = "Frosted Armaments (his frost stance) at 0:46-1:32, 2:18-3:04, 3:50-4:36: Chilling Blade does about 760 on the tank with a 20 s debuff (4 deaths). Howling Wind, Freezing Arrow and Pierce Armor come only in this stance." },
					{ key = "pierce", name = "Pierce Armor", id = 1288908, kind = "tank", level = 2, roles = "tank", act = "Tanks alternate (as in the fastest kill).", src = "log",
						text = "Frost stance only: a 15 s debuff on the tank (guides: -75 % armor), 16 s into the stance and again 21-24 s later (1:02, 1:23, 2:33, 2:54 in the fastest kill, where two tanks alternated). Stops at about 23 %." },
					{ key = "chill", name = "Biting Chill", kind = "raid", level = 0, roles = "healer", act = "Constant raid damage.", src = "log",
						text = "A constant aura: about 150 to all 20 players every 2.3 s, all fight, never growing. 14 deaths." },
				},
				tips = {
					all = { "Serrated Barb on you: personal cooldown. Walk around the traps (from 1:02).",
						"Before Howling Wind (1:00 and 1:29, then 2:32 and 3:01), stand where the push keeps you on the platform." },
					tank = { "Swap on Pierce Armor (1:02, 1:23, and again in each frost stance). Keep him faced away: Burning Blade hits what stands in front of him." },
					healer = { "Six players need dedicated healing for 15 s after every Serrated Barb." },
					dps = { "Melee behind him, never in front. He enrages at about 15 %: the kill has to follow within 30-40 s." },
				},
				timers = {
					{ at = 11.4, text = "First Serrated Barb", level = 1 },
					{ at = 46.0, every = 92.2, text = "Frost stance", level = 0 },
					{ at = 54.4, every = 92.2, text = "Freezing Arrows start", level = 1 },
					{ at = 59.8, every = 92.2, text = "Howling Wind", tip = "Stand so the push keeps you on the platform.", level = 2 },
					{ at = 61.7, every = 92.2, text = "Pierce Armor", level = 1, roles = "tank" },
					{ at = 89.0, every = 92.2, text = "Second Howling Wind", tip = "Stand so the push keeps you on the platform.", level = 2 },
					{ at = 92.1, every = 92.2, text = "Fire stance", tip = "Nobody in front of him but the tank.", level = 1 },
				},
			},
			{ key = "council", name = "Council of Thorns", encounter = 3347, npc = 250084,
				names = { "council of thorns", "elder sendariel", "sendariel", "lady starsong", "baelin ashleaf", "mave whisperwind" },
				summary = "Four druids (guides: one shared health pool), tanked apart. Run from Sendariel's Hurricane, interrupt Whisperwind's Tranquility, cure Starsong's swarm.",
				stats = "12 logged kills (4:06-5:23) and 7 wipes. Health 2.5 million each (guides: shared); a Treant has 44k.",
				abilities = {
					{ key = "hurricane", name = "Hurricane", id = { 1289129, 1289130 }, kind = "move", level = 2, act = "Be 28 yd from Sendariel.", src = "log",
						text = "Sendariel, 3 s cast that lands at 0:33, then every 34 s to the tenth of a second: about 1,500 a hit to about 9 players near him (hit players stood about 14 yd from him). 14 deaths in the kills, 18 in the wipes. Be 28+ yd from Sendariel while he casts. Guides: a 30 s storm with a 50 % slow." },
					{ key = "treants", name = "Force of Nature", id = 1281765, kind = "adds", level = 2, act = "A tank collects them; AoE them down.", src = "log",
						text = "Sendariel, from 0:16, about every 30 s: Treants (36 in the fastest kill). Their melee and Sendariel's are the top killers in kills and wipes alike. A tank collects them; AoE them down." },
					{ key = "tranq", name = "Tranquility", id = 1280634, kind = "interrupt", level = 2, act = "Interrupt.", src = "log",
						text = "Whisperwind, first at 0:21, then every 21-22 s. Guides: it heals the druids' shared health, about 18,000 every 2 s for 10 s. Interrupt every cast (only 17 of 252 finished in the logs)." },
					{ key = "swarm", name = "Mass Insect Swarm", id = 1289133, kind = "dispel", level = 2, act = "Cure the poison. Healing cooldown.", src = "log",
						text = "Starsong, at 0:47 and every 46 s: a poison on all 20 players, about 1,450 a hit (guides: and -25 % hit). Cure it; raid cooldown. It kills eight times more often in wipes than in kills." },
					{ key = "moonfire", name = "Moonfire", id = 1280468, kind = "dispel", level = 1, roles = "healer", act = "Dispel it.", src = "log",
						text = "Starsong, every 17 s from 0:07: about 1,700, Magic. Dispel." },
					{ key = "starsurge", name = "Starsurge", id = 1280472, kind = "interrupt", level = 1, act = "Interrupt if Tranquility is covered.", src = "log",
						text = "Starsong, 3 s cast from about 0:19: about 4,400 on one player, a dps as a rule. 78 % of the casts did not finish in the logs: interrupt it when Tranquility is covered. 7 deaths in the wipes." },
					{ key = "barkskin", name = "Barkskin", id = 1289128, kind = "phase", level = 1, roles = "dps", act = "Guides: switch to another druid.", src = "log",
						text = "Sendariel, at 0:11 and every 21 s. Guides: -75 % damage taken while it is up; switch target." },
					{ key = "maul", name = "Maul", id = { 1289144, 1289137 }, kind = "tank", level = 2, roles = "tank", act = "Tank cooldown.", src = "log",
						text = "Baelin in Dire Bear Form (first at about 0:36; his cycle is 70 s): about 2,500 on his tank every 6 s. Tank cooldown. It marks the wipes: 13 deaths in 7 wipes against 1 in 12 kills." },
					{ key = "cat", name = "Rake, Ferocious Bite, Rip", id = { 1289136, 1289140, 1289142, 1289141 }, kind = "tank", level = 1, roles = "tank", act = "Bleeds on Baelin's tank.", src = "log",
						text = "Baelin in Dire Cat Form (at 0:06, then every 70 s to the tenth of a second): Rake, Ferocious Bite and at 0:17 Rip, a 21 s bleed, on his tank." },
					{ key = "stun", name = "Baelin's stun", id = { 1289143, 1289145 }, kind = "tank", level = 2, roles = "tank", act = "Guides: a second tank taunts Baelin.", src = "log",
						text = "About 4 s after his Empowering Roar, which comes at 1:02 and then every 70 s. Guides: a 10 s stun on his tank; a second tank taunts." },
					{ key = "berserk", name = "Berserk", id = 1289125, kind = "dispel", level = 1, act = "Guides: Tranquilizing Shot.", src = "guide",
						text = "Guides: an enrage that Tranquilizing Shot removes." },
					{ key = "small", name = "Arcane Wrath, Sunfire, Rejuvenation", id = { 1280564, 1280669 }, kind = "info", level = 0, act = "Steady damage on single players.", src = "log",
						text = "Starsong: Arcane Wrath, about 750 on one player every 2.4 s (3 deaths in the kills, 6 in the wipes). Whisperwind: Sunfire, about 1,000 on one player every 7 s, and Rejuvenation every 21 s." },
				},
				tips = {
					all = { "Be 28+ yd from Sendariel while he casts Hurricane (lands 0:33, then every 34 s).",
						"Guides: keep the four druids more than 20 yd apart, their auras strengthen each other.",
						"No logged kill lost a player before 3:07: the fight is lost late, when Hurricane and Treants pile up." },
					dps = { "Interrupt every Tranquility (0:21, then every 21 s). Kill Treants as they come. Switch off a druid with Barkskin." },
					healer = { "Cure Mass Insect Swarm (0:47, then every 46 s) and use a raid cooldown on it. Dispel Moonfire." },
					tank = { "Tanks on Baelin, Sendariel and the Treants. Cooldown for Maul; taunt Baelin when his tank is stunned (4 s after his roar at 1:02, then every 70 s)." },
				},
				timers = {
					{ at = 15.8, text = "First Treants", level = 1 },
					{ at = 20.6, text = "Tranquility: interrupt", level = 1 },
					{ at = 33.3, every = 34.0, text = "Hurricane", tip = "Be 28 yd from Sendariel.", level = 2 },
					{ at = 6.1, every = 70.4, text = "Baelin: cat (bleeds)", level = 0, roles = "tank" },
					{ at = 36.1, text = "Baelin: first bear (Maul)", level = 1, roles = "tank" },
					{ at = 47.3, every = 46.2, text = "Mass Insect Swarm", level = 1 },
					{ at = 61.7, every = 70.4, text = "Baelin's roar: stun in 4 s", tip = "Second tank: taunt when the stun lands.", level = 1, roles = "tank" },
				},
			},
			{ key = "nythus", name = "Nythus the Dreambound", encounter = 3348, npc = 250078, names = { "nythus the dreambound", "nythus" },
				summary = "Brambles take five players every 51 s, and each wave kills more than the one before. Chain lightning on the far players, raid damage all fight.",
				stats = "9 logged kills (4:36-5:50) and 11 wipes. Health 3.33 million; a Crushing Bramble has 18k.",
				abilities = {
					{ key = "embrace", name = "Crushing Brambles", id = { 1271000, 1331365, 1334278 }, kind = "adds", level = 3, voice = "trapped", you = true, act = "Everyone who is free kills the brambles.", src = "log",
						text = "5 players a wave (0:31, then at about 1:22, 2:13, 3:04, 3:55, 4:46; none during Unstable Dream): about 1,240 every 1.5 s for 4.5-30 s (15 s as a rule). A Crushing Bramble appears at each of them 2.6 s later and casts Crushing Embrace. Guides: you are bound and cannot act, the bramble's cast kills you if it finishes, and a stun interrupts it. The top killer in kills and wipes, and later waves kill more: half its deaths in the kills came in wave 6. Everyone who is free kills brambles." },
					{ key = "lightning", name = "Emerald Lightning", id = { 1270262, 1296416 }, kind = "spread", level = 2, act = "Ranged 15 yd apart.", src = "log",
						text = "2 s cast at 0:11, then about every 16 s: about 2,650 on a player far from him that jumps to anyone within 12 yd. 9 deaths in the kills, 53 in the wipes. Guides: up to 20 jumps, growing each time. Stay 15 yd apart." },
					{ key = "breath", name = "Breath of Decay", id = 1315237, kind = "frontal", level = 2, roles = "tank", act = "Face him away; tanks alternate.", src = "log",
						text = "3 s cast at 0:17, then about every 18 s: about 3,800 in front of him and a 30 s debuff (guides: +60 % Nature damage taken). Face him away; the tanks alternated in the fastest kill. It killed nobody in the kills and 23 in the wipes." },
					{ key = "agony", name = "Rootbound Agony", id = 1270257, kind = "raid", level = 0, roles = "healer", act = "Constant raid healing.", src = "log",
						text = "About 240 to all 20 players every 2 s from pull to kill (guides: Nature damage): the largest damage source (6 deaths in the kills, 36 in the wipes)." },
					{ key = "dream", name = "Unstable Dream", id = { 1270643, 1270810 }, kind = "phase", level = 1, act = "Guides: the raid takes 15 % more damage; heal up.", src = "log",
						text = "5 s cast that lands at 0:57 and lasts until 1:27; no brambles during it, and players took falling damage at about 0:59. Guides: the raid gains mana regeneration and haste but takes 15 % more damage." },
					{ key = "waking", name = "Dreamless Waking", id = 1270648, kind = "burn", level = 2, roles = "dps", act = "Guides: he is stunned and takes double damage. Burn.", src = "log",
						text = "At 1:27, when Unstable Dream ends. Guides: he is stunned for 10 s and takes double damage. Burn." },
					{ key = "outburst", name = "Anguished Outburst", id = 1271091, kind = "raid", level = 1, act = "Heal the two players hit.", src = "log",
						text = "Seen in wipes only, with him at 14-36 % health: about 1,650 on 2 players every 1.2 s." },
				},
				tips = {
					all = { "Brambles up: everyone who is free kills them, every wave, and faster the later it gets.",
						"Ranged: 15 yd apart (Emerald Lightning aims at the players farthest from him). Guides: the fight ends at 10 %.",
						"7 of 11 logged wipes lost their first player before 0:45, to brambles or lightning." },
					tank = { "Face him away (Breath of Decay) and alternate on each Breath. In the wipes his melee killed 24 and the Breath 23; in the kills neither killed anyone." },
					dps = { "Save cooldowns for Dreamless Waking at 1:27." },
					healer = { "Constant raid healing (Rootbound Agony). The five bramble targets take 1,240 every 1.5 s for up to 30 s." },
				},
				timers = {
					{ at = 11.4, text = "First Emerald Lightning", level = 1 },
					{ at = 16.7, text = "First Breath of Decay", level = 0, roles = "tank" },
					{ at = { 30.7, 81.7, 132.7, 183.7, 234.7, 286 }, text = "Crushing Brambles", tip = "Everyone who is free kills them.", level = 2 },
					{ at = 57.0, text = "Unstable Dream", level = 1 },
					{ at = 87.0, text = "Dreamless Waking: burn", level = 1 },
				},
			},
			{ key = "wildking", name = "The Wild King", encounter = 3349, npc = 250079, names = { "the wild king", "wild king", "valdrus blackthorne", "valdrus" },
				summary = "Animal forms in no fixed order, one cast that must be interrupted, spirits that fixate players from 63 %, and every form at once from 45 %.",
				stats = "6 logged kills (6:42-8:48) and 12 wipes. Health 3.98 million; a Wild Spirit has 25k.",
				abilities = {
					{ key = "dreamfall", name = "Dreamfall", id = 1269045, kind = "interrupt", level = 2, act = "Interrupt within 2.5 s.", src = "log",
						text = "3 s cast starting at about 0:55 (0:54-0:57; in one kill at 1:31). If it lands, all 20 players take about 320 every 2 s for the rest of the fight (guides: Nature damage): the largest damage source, and no dispel removes it. An interrupt 2.5 s in worked; 2.9 s was too late." },
					{ key = "spirit", name = "Fixate (Wild Spirit)", id = 1327369, kind = "you", level = 3, voice = "fixate", you = true, act = "Take it away from the raid; the others kill it.", src = "log",
						text = "A Wild Spirit chases you for about 18 s and detonates on contact for about 4,300 around it. Keep it away from the raid while the others kill it. Detonations and spirit melee were 36 % of all wipe deaths; four of the six kills had no detonation at all." },
					{ key = "convoke", name = "Convoke the Spirits", id = 1269047, kind = "adds", level = 2, act = "Spirits from now on: kill each before it reaches its target.", src = "log",
						text = "3 s cast at about 63 % health (2:19-2:55). From about 10 s later a Wild Spirit spawns every 8 s, 32-48 a fight, each fixating a player." },
					{ key = "wildform", name = "Wild Form", id = 1269150, kind = "phase", level = 2, act = "Every form at once: spread, cure, cooldowns.", src = "log",
						text = "At about 45 % health (3:15-5:33; guides: a 15 s cast): Malignancy, Chain Lightning and Dire Laceration all at once, plus Assimilation, to the end." },
					{ key = "assimilation", name = "Assimilation", id = { 1269048, 1269532 }, kind = "move", level = 2, act = "Guides: leave the pool.", src = "log",
						text = "Wild Form. Guides: a pool every 10 s that hurts you and heals him. Leave it." },
					{ key = "forms", name = "Form changes", id = { 1268815, 1268826, 1268774 }, kind = "phase", level = 1, act = "Watch which form he takes.", src = "log",
						text = "3 s cast at 0:23, then every 35-48 s: Spider, Thunder Lizard or Dread Raven, each for about 37 s. The order is different from fight to fight (12 different orders in 18 fights): watch which form he takes." },
					{ key = "malignancy", name = "Malignancy", id = 1269624, kind = "dispel", level = 2, roles = "healer", act = "Cure the poison.", src = "log",
						text = "Spider form: first 10-13 s after he takes the form, then every 8-11 s. Wild Form: every 18-23 s. A poison on about 19 players, about 1,000 a hit. Cure it. 17 deaths in the wipes." },
					{ key = "tomb", name = "Silken Tomb", kind = "adds", level = 2, roles = "dps", act = "Guides: break the tombs.", src = "guide",
						text = "Guides: in Spider form he webs 5 players, who cannot act. Break the tombs with AoE." },
					{ key = "chain", name = "Chain Lightning", id = 1269904, kind = "spread", level = 2, act = "Everyone but the tank 11 yd from him.", src = "log",
						text = "Thunder Lizard form (first 8-10 s after he takes it) and Wild Form (every 11-16 s): about 2,850 on the tank that jumps to players within about 5 yd of him, about 3 hit a cast. Everyone but the tank 11+ yd from him. 50 deaths in the wipes: the top killer there after the spirits." },
					{ key = "slam", name = "Savage Slam", id = { 1269868, 1269877 }, kind = "spread", level = 2, act = "Guides: spread; he charges a player.", src = "log",
						text = "Thunder Lizard form only, 3 s cast: first 15-17 s after he takes the form, then about every 11 s. About 1,850 on about 4 players. Guides: he charges a random player; damage within 15 yd and a 4 s stun." },
					{ key = "laceration", name = "Dire Laceration", id = 1269603, kind = "tank", level = 2, roles = "tank", act = "Tank cooldown. Guides: swap.", src = "log",
						text = "Dread Raven form (and Wild Form): about 650 a tick on the tank for 30 s. Guides: also -50 % healing; swap." },
					{ key = "screech", name = "Dreadful Screech", id = 1269585, kind = "fear", level = 2, act = "Tremor Totem, Fear Ward.", src = "log",
						text = "Dread Raven form: 16 s after he takes the form. Guides: fears 4-5 players near him for 5 s, and also comes in Wild Form (the logged timings show it in Dread Raven form only). Tremor Totem, Fear Ward." },
					{ key = "wrath", name = "Cosmic Wrath", kind = "tank", level = 1, roles = "tank", act = "Tank cooldown.", src = "log",
						text = "About 4,300 on the tank from 0:02, as little as 2.4 s apart, about 15 hits a fight. Guides: a 2 s cast." },
				},
				tips = {
					all = { "Fixated by a Wild Spirit (from about 63 %): take it away from the raid; everyone else kills it before it reaches you.",
						"Not the tank: stay 11+ yd from him in Thunder Lizard form and in Wild Form (Chain Lightning).",
						"Every death in the six logged kills came after 4:00." },
					tank = { "Cooldowns for Cosmic Wrath (4,300 a hit), Chain Lightning and Dire Laceration. Guides: two tanks, swap on Dire Laceration." },
					healer = { "Cure Malignancy (every 8-11 s in Spider form, every 18-23 s in Wild Form). If Dreamfall lands it ticks on everyone to the end." },
					dps = { "Interrupt Dreamfall: the 3 s cast starts at about 0:55 and must be stopped within 2.5 s. Kill Wild Spirits before they reach their target." },
				},
				timers = {
					{ at = 23, text = "First form change", level = 0 },
					{ at = 54.5, text = "Dreamfall cast", tip = "Interrupt it within 2.5 s.", level = 2 },
				},
			},
		},
	},
	---------------------------------------------------------------------------------------------------
	{ key = "barrow", name = "The Barrow Deeps", size = 10, map = 3052, zones = { "barrow deeps", "the barrow deeps" },
		note = "Bosses 1-5 are killed and logged. Guides: the rest sit behind the Brooch of the Wardens door. Nobody has logged a pull there, so their abilities are what the guides read from the game files.",
		bosses = {
			{ key = "chillhowl", name = "Chillhowl", encounter = 3491, npc = 259867, names = { "chillhowl" },
				summary = "Spikes and boulders aimed at players, and every 51 s a pull-in followed 11 s later by a smash you must be 20 yd away from.",
				stats = "40 logged kills, 2:09-5:36 (median 3:04). Health 781k.",
				signals = {
					{ key = "squall", on = "channel", gap = 20, label = "Frigid Squall: his channel starts", text = "FRIGID SQUALL", tip = "Furious Smash in 11 s: get 20 yd from him.", level = 2 },
					{ key = "toss", on = "done", min = 1.3, max = 2.0, gap = 3, ability = "snowlder", label = "Snowlder Toss: a cast that ends after 1.5 s (his others take 1 s)",
						dodge = "SNOWLDER ON YOU — MOVE", feed = "Snowlder Toss on %s" },
				},
				abilities = {
					{ key = "stalagmite", name = "Stalagmite Upheaval", id = { 1302987, 1305105, 1302989 }, kind = "move", level = 2, act = "Move now, away from everyone.", src = "log",
						text = "First at 0:12, then about every 10 s: 2-3 players are hit about 2 s after the cast (1-5 s), in two parts, about 3,300 in all. The top killer (49 of 86 logged deaths). No source shows a debuff on the targets, so the game cannot play a sound for it: watch the cast. Move the moment it is cast and stay 25 yd from the other targets; players hit together stood about 9 yd apart. Guides: two spikes travel underground in a line from him to random players and hit within 5 yd." },
					{ key = "snowlder", name = "Snowlder Toss", id = { 1302766, 1302770 }, kind = "you", level = 3, act = "Move off your spot.", src = "log",
						text = "First at 0:16, then irregularly (about every 24 s), and 18-21 s after each Frigid Squall starts: he turns to a player far from him during a 1.5 s cast, and about 2 s after it ends the boulder does about 3,500 where they stood (guides: Frost, within 5 yd, with a knockback). 56 % of the tosses hit; 10 deaths; never a tank. The game hides who the target is, so there is no sound: the text MOVE lights up if the cast is aimed at you. Move off your spot." },
					{ key = "squall", name = "Frigid Squall", id = 1302882, kind = "raid", level = 2, act = "Walk against the pull. Smash in 11 s.", src = "log",
						text = "10 s channel, first at about 0:39 (0:31-0:46), then every 51 s: pulls everyone in with a Blizzard on the whole raid, about 26,000 in all each time. Blizzard is the largest damage source (5 deaths). Walk against the pull. Furious Smash follows 11 s after it starts." },
					{ key = "smash", name = "Furious Smash", id = 1304936, kind = "move", level = 2, act = "Everyone but the tank: 20 yd from him.", src = "log",
						text = "Exactly 11 s after each Frigid Squall starts: 1 s cast, about 2,300 within 20 yd of him (4 deaths, three of them in one cast). Everyone but the tank 20+ yd away. Guides: Frost damage, and it leaves a Snowdrift." },
					{ key = "slam", name = "Rime Slam", id = 1302623, kind = "tank", level = 1, roles = "tank", act = "Swap before 20 stacks of Bitter Cold.", src = "log",
						text = "1 s cast at 0:09, then about every 10 s: about 2,200 on the tank (4 deaths). Bitter Cold stacks on the tank, up to 42 in the logs (guides: one stack and +2 % per Rime Slam, permanent). It hit 27 % harder at 20+ stacks: swap before 20 (guides say at about 10). The fastest kill swapped the most." },
					{ key = "snowdrift", name = "Snowdrift", id = 1305338, kind = "info", level = 0, act = "Do not stand in the patch.", src = "log",
						text = "Guides: patches left by Furious Smash. In the logs: small damage to the few players who stand in them." },
				},
				tips = {
					all = { "Spikes or a boulder on the way: move at once, away from everyone. Neither comes with a debuff, so watch his casts.",
						"Cheapest spots in the logs: melee behind him, ranged and healers 25-35 yd behind him. The players farthest out are the ones Snowlder Toss picks.",
						"After Frigid Squall pulls you in, be 20+ yd from him within 11 s (Furious Smash)." },
					tank = { "Swap before 20 stacks of Bitter Cold, with a taunt each time. His melee killed 9, five of them tanks." },
					healer = { "Raid cooldown on each Frigid Squall (Blizzard). A Snowlder Toss that hits does 3,500 to one player, a healer as often as a dps." },
				},
				timers = {
					{ at = 9.3, text = "First Rime Slam", level = 0, roles = "tank" },
					{ at = 11.9, text = "First Stalagmites", level = 1 },
					{ at = 15.6, from = "squall", after = 18.1, text = "Snowlder Toss cast", tip = "Aimed at a far player: be ready to move.", level = 1 },
					{ at = 39.2, every = 51, from = "squall", after = 51, text = "Frigid Squall", tip = "Pull-in. Then run 20 yd out.", level = 2 },
					{ at = 50.2, every = 51, from = "squall", after = 11, text = "Furious Smash", tip = "Be 20 yd from him.", level = 2 },
				},
			},
			{ key = "tangleclaw", name = "Elder Tangleclaw", encounter = 3486, npc = 259904, names = { "elder tangleclaw", "tangleclaw" },
				summary = "Two totems at a time, all four at 30 %. Kill the Fire Totem first. Chain Lightning on the far players.",
				stats = "38 logged kills, 2:27-6:43 (median 4:17). Health 714k; a totem has 31k.",
				abilities = {
					{ key = "totems", name = "Summon Totem", id = 1298801, kind = "adds", level = 2, roles = "dps", act = "Fire Totem first.", src = "log",
						text = "First at 0:14, then roughly every 45 s: two totems of four (Fire, Wind, Water, Earth). The longer the fight, the more totems. Guides' kill order: Fire, Wind, Water, Earth." },
					{ key = "nova", name = "Flame Nova (Fire Totem)", id = 1298920, kind = "raid", level = 2, act = "Kill the Fire Totem.", src = "log",
						text = "The Fire Totem hits the whole raid every 3 s (about 550 each, 5,100 a pulse in all) for as long as it lives; guides: growing 20 % a pulse. Kill it first: the logs killed it in 11 s. 2 deaths." },
					{ key = "bubble", name = "Crushing Waters (Water Totem)", id = 1301177, kind = "adds", level = 3, voice = "trapped", you = true, act = "Guides: break the bubble on the trapped player.", src = "log",
						text = "One player at a time takes about 670 every 3 s (2 deaths). Guides: you are trapped in a bubble and cannot act, and killing the totem does not free you; the bubble must be broken. It stops when he is at about 24 %." },
					{ key = "earth", name = "Call of the Earth (Earth Totem)", id = 1299020, kind = "adds", level = 1, roles = "tank", act = "Tank the Rumblers.", src = "log",
						text = "The Earth Totem lives about 24 s and calls 2-5 Raging Rumblers, 3 s after its cast. A tank picks them up: their melee killed 3. Guides: they vanish with the totem." },
					{ key = "assault", name = "Furious Assault (Wind Totem)", id = { 1298962, 1299004 }, kind = "tank", level = 1, roles = "tank", act = "Guides: kill the Wind Totem; the tank takes more.", src = "log",
						text = "Cast by the Wind Totem; the logs show no damage or debuff from it. Guides: he gains 10 % attack speed per melee hit until the totem dies." },
					{ key = "chain", name = "Chain Lightning", id = 1302131, kind = "spread", level = 2, act = "Ranged 12 yd apart.", src = "log",
						text = "3 s cast at 0:08, then every 14.5 s: about 2,200 on a player far from him (those hit stood about 21 yd away). Four casts of five hit one player; 12 % jumped on to 5 players, who stood about 10 yd apart. 6 deaths. Ranged stay 12+ yd apart. It could not be interrupted in the logs." },
					{ key = "resurgence", name = "Totemic Resurgence", id = 1302496, kind = "phase", level = 2, act = "All four totems: raid cooldown, Fire Totem first.", src = "log",
						text = "At 30 % health, once (1:43-4:54 in the logs): all four totems within 3 s. Raid cooldown, kill the Fire Totem." },
				},
				tips = {
					all = { "Ranged: 12+ yd apart for Chain Lightning. At 30 % all four totems come at once.",
						"Melee is the top killer here (11 of 22 logged deaths: the boss 8, Rumblers 3). The safest spot in the room is behind him in melee range." },
					dps = { "Fire Totem first, always. Guides: then Wind, Water, Earth, and break the bubble on a trapped player." },
					tank = { "Two tanks: one on the boss, one for the Rumblers from the Earth Totem." },
					healer = { "Raid cooldown at Totemic Resurgence (30 %) and whenever a Fire Totem is up." },
				},
				timers = {
					{ at = 8.3, every = 14.5, text = "Chain Lightning", level = 0 },
					{ at = 13.9, text = "First totems", level = 1 },
				},
			},
			{ key = "khalith", name = "Khalith the Dreadspinner", encounter = 3489, npc = 259902, targetFrom = "khalith",
				names = { "khalith the dreadspinner", "khalith and arrax", "khalith", "kalith", "broodweaver arrax", "arrax" },
				summary = "Two spiders with separate health. Arrax is tanked and does all the damage; Khalith is not tanked: she fixates a player for 20 s at a time.",
				stats = "38 logged kills, 2:11-4:48 (median 3:39). Health: Arrax 572k, Khalith 381k.",
				target = "FIXATE ON YOU — RUN, STAY OFF THE WEBS",
				abilities = {
					{ key = "fixate", name = "Fixate", id = 1308207, kind = "you", level = 3, voice = "fixate", you = true, act = "Run. Away from the raid and the melee.", src = "log",
						text = "Khalith chases one player for about 20 s, then the next (first at 0:01, about every 21 s; 102 of 108 targets were not tanks). Keep moving, away from the raid and the melee (guides: and off the webs). Khalith herself did no damage in the logs: what she does on reaching you is Coiled Gallows." },
					{ key = "gallows", name = "Coiled Gallows", id = { 1308194, 1292267, 1292296 }, kind = "move", level = 2, act = "Guides: do not touch the web; break cocoons.", src = "log",
						text = "Khalith casts it on her fixated player, 1-21 s into the Fixate (seen in 20 of 38 kills; in the rest the kiting kept her away). In the two casts where it was measured she stood 6-7 yd from the player. It ends that Fixate within a second and did no damage in the logs. Guides: 3 s cast, a web trap; whoever touches it is cocooned until the web is destroyed. Break cocoons at once." },
					{ key = "venom", name = "Paralyzing Venom", id = 1308190, kind = "info", level = 1, act = "Do not let Khalith reach her target.", src = "dm",
						text = "From the game files: a 10 s stun that cannot be removed, when Khalith reaches her fixated player." },
					{ key = "blight", name = "Ruinous Blight", id = 1292328, kind = "dispel", level = 2, act = "Cure the poison. Raid healing.", src = "log",
						text = "Arrax: about 1,740 to everyone at 0:20 and every 25.5 s, to the second, then a poison ticking every 3 s (guides: Nature damage). It cannot be outranged. Most deaths come from it (18 of 27), 16 of them after 2:30. Cure the poison right after each hit." },
					{ key = "pierce", name = "Dreadful Pierce", id = 1292327, kind = "tank", level = 2, roles = "tank", act = "Tank cooldown.", src = "log",
						text = "Arrax: 2 s cast at 0:13, then every 13-17 s: about 2,250 on the tank. One tank is enough." },
					{ key = "enrage", name = "Enrage", id = 1311115, kind = "burn", level = 1, act = "Arrax is dead: finish Khalith.", src = "log",
						text = "Khalith enrages 4-12 s after Arrax stops acting: seen in the 5 of 38 logs where Arrax went down well before the end. In the fastest kill Arrax died first, at about 1:25, and nobody took damage after that." },
					{ key = "berserk", name = "Berserk (Arrax)", id = 26662, kind = "info", level = 0, roles = "tank", act = "Guides: Arrax hits faster; tank cooldown.", src = "guide",
						text = "Listed for Arrax by one guide and one other boss mod. Guides: +150 % attack speed and +500 damage; what triggers it is unknown." },
					{ key = "webs", name = "Binding Webs", id = 1310530, kind = "info", level = 0, act = "Guides: do not kite through the webs.", src = "guide",
						text = "Guides: floor webbing that slows by 30 %. Do not kite through it." },
				},
				tips = {
					all = { "Fixated: keep moving, away from the raid and the melee. Guides: stay off the webs, and everyone else keeps Khalith slowed (Hamstring, Crippling Poison, Frost Shock, Earthbind Totem).",
						"Only the tank stands in front of Arrax; ranged and healers 25-35 yd behind him. The worst spot in the logs was 8-15 yd in front of him. Guides: break cocoons at once." },
					healer = { "Cure the poison from Ruinous Blight right after each hit (Poison Cleansing Totem); raid healing every 25 s." },
					dps = { "Kill Arrax first, then Khalith: the fastest logged kill did, and took no damage once Arrax was dead." },
					tank = { "One tank, on Arrax. Cooldown or a shield for Dreadful Pierce if you are low." },
				},
				timers = {
					{ at = 12.7, every = 15.4, text = "Dreadful Pierce", level = 0, roles = "tank" },
					{ at = 20.4, every = 25.5, text = "Ruinous Blight", level = 1 },
				},
			},
			{ key = "well", name = "Well of Sorrow", encounter = 3483, npc = 259866, names = { "well of sorrow" },
				summary = "Three players get a stacking debuff every 30 s and must stand apart; adds every 40 s; an enrage at 4:00.",
				stats = "38 logged kills, 3:07-4:06 (median 3:44). Health 1.05 million; a Corrupted Tear has 14k.",
				abilities = {
					{ key = "power", name = "Power Overwhelming", id = { 1293537, 1311134 }, kind = "you", level = 3, voice = "away", you = true, act = "Stand 10 yd from everyone.", src = "log",
						text = "3 s cast that lands at 0:14, then every 30 s: 3 random players get a debuff that adds a stack every 3 s and hurts them and everyone within about 10 yd (neighbours take about 470 a tick; the largest tick on a carrier was 3,380). It kills its carrier after about a minute (30 of 67 logged deaths, at 14-28 stacks). Stand 10+ yd from everyone; a tank who carries it is the worst case. Guides: free spells and haste while you have it, and the green puddle from a dead Corrupted Tear clears it. In the logs two debuffs of three went away early, after 53 s as a rule, with no dispel cast." },
					{ key = "tears", name = "Summon Tears", id = { 1293400, 1293401 }, kind = "adds", level = 2, act = "Second tank picks them up; kill them.", src = "log",
						text = "3 Corrupted Tears a wave: 0:30, 1:11, 1:51, 2:31, 3:12. A Tear lives 7-41 s. A second tank holds them. The fifth wave kills the most (11 of 13 add deaths): finish before 3:12 if you can." },
					{ key = "flood", name = "Merciless Flood", id = 1293569, kind = "raid", level = 1, roles = "healer", act = "Raid damage: heal up.", src = "log",
						text = "2 s cast: about 1,500 to all 10 players (guides: Frost), first at 0:25 and then every 23-34 s, 28 s as a rule. It cannot be outranged. 16 deaths, 14 of them after 2:48." },
					{ key = "press", name = "Hydraulic Press", id = 1293599, kind = "tank", level = 1, roles = "tank", act = "Main tank hit; no swap.", src = "log",
						text = "About 2,500 on the main tank (guides: Frost), first at 0:17, then every 15-23 s. No swap in the logs. 3 deaths, all after 3:00." },
					{ key = "enrage", name = "Enrage", id = 1335469, kind = "burn", level = 2, act = "Kill it now.", src = "log",
						text = "At 4:00. Only two logged kills lasted that long, and in both a spell fired at 4:00 to the tenth of a second, followed by tank deaths; other boss mods time an enrage there too." },
					{ key = "swell", name = "Violent Swell", id = 1293604, kind = "phase", level = 2, act = "Guides: repeating raid damage; finish the fight.", src = "guide",
						text = "Guides: about 940 Frost to everyone, repeating; they call it the enrage. Another boss mod's own pulls saw it start only after 4-7 players had died, not on a clock. The kill logs studied here do not show it." },
				},
				tips = {
					all = { "With Power Overwhelming: 10+ yd from everyone. Guides: drop it in a green puddle when the stacks get high.",
						"Kill it before 3:12 (the fifth add wave) if you can, and before 4:00 at the latest." },
					tank = { "Main tank alone on the boss (Hydraulic Press); second tank picks up every wave of Tears, with a cooldown on the fifth." },
					healer = { "Keep the three Power Overwhelming carriers alive. Raid cooldown on Merciless Flood after 2:40." },
				},
				timers = {
					{ at = 13.9, every = 30.4, text = "Power Overwhelming", tip = "If you get it: 10 yd from everyone.", level = 1 },
					{ at = 17.3, text = "First Hydraulic Press", level = 0, roles = "tank" },
					{ at = 25.1, text = "First Merciless Flood", level = 0, roles = "healer" },
					{ at = 30.2, every = 40.2, text = "Corrupted Tears", level = 1 },
					{ at = 240, text = "ENRAGE", tip = "Kill it now.", level = 2 },
				},
			},
			{ key = "amethrax", name = "Amethrax", encounter = 3484, npc = 259907, names = { "amethrax" },
				summary = "A 61 s cycle: Attunement, three Crystal Breakers the tanks take in turn, Expulsion, two Geode Pulses.",
				stats = "38 logged kills, 2:31-4:43 (median 3:20). Health 857k.",
				abilities = {
					{ key = "breaker", name = "Crystal Breaker", id = 1322304, kind = "frontal", level = 2, act = "Tanks in turn. Nobody else within 10 yd of him.", src = "log",
						text = "1 s cast, three per cycle, 10 s apart (0:41, 0:51, 1:01, then 1:42, 1:52, 2:02 ...): about 4,100 and a 20 s debuff, Jagged Wounds. Guides: a Physical frontal cone with a knockback, and Jagged Wounds makes the next one hit 50 % harder. Tanks take them in turn: A, B, A. Nobody else within 10 yd of him (those hit stood about 10 yd from him, the others about 23 yd): 26 deaths, 14 of them not tanks." },
					{ key = "attunement", name = "Amethyst Attunement", id = 1304518, kind = "move", level = 2, act = "Ground areas erupt in 4 s: move out.", src = "log",
						text = "3 s cast at 0:33, then every 61 s: opens the Crystal Breakers, and 4 s later Unstable Amethyst erupts under 3 players. Move out." },
					{ key = "expulsion", name = "Amethyst Expulsion", id = 1305127, kind = "move", level = 2, act = "Ground areas erupt in 4 s: move out.", src = "log",
						text = "3 s cast at 1:04, then every 61 s: 4 s later Unstable Amethyst erupts under 5 players. Move out. Guides: it spawns a crystal that stays for the rest of the fight." },
					{ key = "unstable", name = "Unstable Amethyst", id = 1306262, kind = "move", level = 2, act = "Leave the area.", src = "log",
						text = "Ground areas after Attunement and Expulsion: about 575 a hit; an Expulsion's areas do three times the damage of an Attunement's. 6 deaths, all after 3:10. Leave them. Guides: Arcane damage near a big crystal; stay away from crystals." },
					{ key = "pulse", name = "Geode Pulse", id = 1305867, kind = "raid", level = 1, roles = "healer", act = "Raid damage in pairs: healing cooldown.", src = "log",
						text = "Damage to all 10 players plus a 5 s tick (guides: Arcane), about 19,600 on the raid per cast, in pairs 12 s apart: 0:08 and 0:20, then 1:12 and 1:24, 2:13 and 2:25, 3:13 and 3:25. It cannot be outranged. The largest damage source; 6 deaths." },
					{ key = "melee", name = "Melee during tank swaps", kind = "info", level = 1, act = "Next tank: have threat before the swap.", src = "log",
						text = "His melee killed 19 players who were not tanks, nearly all in the Crystal Breaker windows: the next tank must have threat before the current one lets go." },
				},
				tips = {
					all = { "Nobody but the tanks within 10 yd of him during Crystal Breakers. Melee behind him, 8-15 yd out.",
						"Leave the ground areas 4 s after Attunement (0:33) and Expulsion (1:04), every cycle." },
					tank = { "Take the three Crystal Breakers in turn (A, B, A; guides: back to a wall), and have threat before the other tank lets go." },
					healer = { "Raid cooldown on the Geode Pulse pairs (1:12 and 1:24, 2:13 and 2:25)." },
				},
				timers = {
					{ at = { 7.7, 19.9, 72, 84, 133, 145, 193, 205, 254, 266 }, text = "Geode Pulse", level = 0, roles = "healer" },
					{ at = 33.2, every = 60.7, text = "Amethyst Attunement", tip = "Move out of the area 4 s later.", level = 1 },
					{ at = 41.2, every = 60.7, text = "Crystal Breaker x3", tip = "Only the tanks within 10 yd of him.", level = 2 },
					{ at = 50.9, every = 60.7, text = "Crystal Breaker 2", level = 0, roles = "tank" },
					{ at = 60.6, every = 60.7, text = "Crystal Breaker 3", level = 0, roles = "tank" },
					{ at = 63.6, every = 60.7, text = "Amethyst Expulsion", tip = "Move out of the area 4 s later.", level = 1 },
				},
			},
			{ key = "dellynar", name = "Del'lynar Songwood", encounter = 3487, npc = 259911, names = { "del'lynar songwood", "del'lynar", "dellynar" },
				summary = "Not killed yet: from the game files only.", unverified = true,
				abilities = {
					{ key = "tempest", name = "Runic Tempest", id = 1295651, kind = "you", level = 3, voice = "away", you = true, act = "Move away from others.", src = "dm",
						text = "A rune on one player: damage within 5 yd for 12 s. Move away from others." },
					{ key = "timestop", name = "Time Stop", id = 1297966, kind = "raid", level = 2, act = "The raid is stunned for 12 s.", src = "dm",
						text = "The raid is stunned for 12 s." },
					{ key = "advance", name = "Inexorable Advance", id = 1297898, kind = "move", level = 2, act = "Get 10 yd from him and his images.", src = "dm",
						text = "He teleports; blasts within 10 yd of him and of each Arcane Image." },
					{ key = "orb", name = "Arcane Orb", id = 1295764, kind = "tank", level = 1, roles = "tank", act = "On the tank: Arcane Vulnerability.", src = "dm",
						text = "Flies at his target; applies Arcane Vulnerability for 30 s." },
					{ key = "mana", name = "Overflowing Mana", id = 1297904, kind = "move", level = 1, act = "Leave the pool.", src = "dm",
						text = "Pools on the ground." },
				},
				tips = UNKILLED,
			},
			{ key = "sayaad", name = "Ravus and Darlissa", encounter = 3485, npc = 259905, names = { "ravus and darlissa", "ravus", "darlissa", "torment of the sayaad" },
				summary = "Not killed yet: from the game files only.", unverified = true,
				abilities = {
					{ key = "attraction", name = "Primal Attraction", id = 1292375, kind = "you", level = 3, voice = "marked", you = true, act = "Walk to your soulmate.", src = "dm",
						text = "Players must walk to their \"soulmate\"; the first to arrive becomes Love Crazed." },
					{ key = "subjects", name = "Subjects", id = 1293030, kind = "phase", level = 2, act = "They enrage at 7 followers.", src = "dm",
						text = "Each boss grows stronger per follower and enrages at 7." },
					{ key = "bondage", name = "Eternal Bondage", id = 1292353, kind = "info", level = 0, act = "The two share health.", src = "dm",
						text = "The two share health." },
				},
				tips = UNKILLED,
			},
			{ key = "sonya", name = "Sonya Darkhallow", encounter = 3490, npc = 259912, names = { "sonya darkhallow", "sonya darkhollow", "sonya", "the fallen warden", "fallen warden" },
				summary = "Not killed yet: from the game files only.", unverified = true,
				abilities = {
					{ key = "shadows", name = "Enveloping Shadows", id = 1292989, kind = "you", level = 3, act = "Move off your spot.", src = "dm",
						text = "3 s cast, then knives at one player's position. Move off your spot." },
					{ key = "step", name = "Shadowstep", id = 1293181, kind = "you", level = 3, act = "Move: a wave comes at your spot.", src = "dm",
						text = "She appears next to a player and sends a wave at their position." },
					{ key = "barrage", name = "Shadow Barrage", id = 1305053, kind = "move", level = 2, act = "Leave the ring and the pool.", src = "dm",
						text = "3 s cast: a ring with a knockback that leaves a Shadow Pool." },
					{ key = "wave", name = "Shadow Wave", id = 1293251, kind = "move", level = 1, act = "Knockback: mind your back.", src = "dm",
						text = "2 s cast, 30 yd, knockback." },
					{ key = "knives", name = "Fan of Knives", id = 1292396, kind = "raid", level = 0, act = "Damage around her.", src = "dm", text = "Damage around her." },
				},
				tips = UNKILLED,
			},
			{ key = "umbrinoth", name = "Umbrinoth", npc = 259913, names = { "umbrinoth" },
				summary = "Tied to the quest The Darkened Glaive. Not killed yet: from the game files only.", unverified = true,
				abilities = {
					{ key = "doom", name = "Mark of Doom", id = { 1295704, 1296016 }, kind = "you", level = 3, voice = "bomb", you = true, act = "Step 3 yd away and get dispelled.", src = "dm",
						text = "If it is not dispelled it kills you and everyone within 3 yd; dispelled it bursts for a little within 3 yd. Step away and get dispelled." },
					{ key = "chaos", name = "Mark of Chaos", id = 1295767, kind = "you", level = 3, voice = "runout", you = true, act = "Take it away from the group.", src = "dm",
						text = "Leaves Legion Flames; an Infernal spawns where you stand when it expires. Take it away from the group." },
					{ key = "tear", name = "Nether Tear", id = 1295984, kind = "adds", level = 1, act = "Imps for 15 s: kill them.", src = "dm",
						text = "3 s cast: an imp portal for 15 s." },
				},
				tips = UNKILLED,
			},
		},
	},
	---------------------------------------------------------------------------------------------------
	{ key = "onyxia", name = "Onyxia's Lair", size = 40, map = 249, zones = { "onyxia's lair", "onyxias lair" },
		note = "The Classic fight with Forever additions: Onyxian Lair Guards in the air phase. One guide reports that she is no longer immune to Fire.",
		bosses = {
			{ key = "onyxia", name = "Onyxia", encounter = 1084, npc = 10184, names = { "onyxia" },
				summary = "Ground, in the air from about 2:40 to 5:35, then ground again with fear. Stand at her sides: her breath kills anyone but the tank.",
				stats = "30 logged kills, 6:54-9:56 (median 8:57). Health 6.04 million; a Lair Guard has 472k, a whelp 34k.",
				abilities = {
					{ key = "breath", name = "Flame Breath", id = 18435, kind = "frontal", level = 2, act = "Only the tank in front of her.", src = "log",
						text = "Ground phases, first at 0:17, then every 18 s: about 5,800 in a cone in front of her. A player who is not the tank dies 62 % of the time. The top killer (90 of 326 logged deaths; one breath killed 18). After a Bellowing Roar she turns: a breath or Tail Sweep follows within 8 s." },
					{ key = "cleave", name = "Cleave", id = 19983, kind = "frontal", level = 2, act = "Only the tank in front of her.", src = "log",
						text = "Ground phases, every 9 s from 0:06: about 5,200 on anyone but the tank in front of her. With Flame Breath it killed 18 players in the first 25 s of logged kills: nobody in front at the pull." },
					{ key = "fireball", name = "Fireball", id = 18392, kind = "spread", level = 2, act = "Stay 10 yd apart.", src = "log",
						text = "Air phase, 3 s cast every 3 s, from about 2:39 (2:18-3:08, with her at about 58 % health; she passes 66 % some 25 s earlier) to about 5:35 (at 37-40 %): about 3,300 on a random player and everyone within 8 yd, 2 players a cast as a rule (72 deaths). Stay 10 yd apart. It could not be interrupted in the logs." },
					{ key = "deep", name = "Deep Breath", id = { 1297517, 22191, 17086, 18351 }, kind = "move", level = 3, act = "Guides: get out of the line she faces.", src = "log",
						text = "Air phase, 5 s cast, in 18 of 30 kills (1-3 times, the first at about 3:47): about 5,100, lethal; one hit 21 players (45 deaths), four hit nobody. Heated Ground follows it. The logs do not show its path. Guides: it goes along the line she faces when she takes a deep breath; get out of that line." },
					{ key = "guards", name = "Onyxian Lair Guards", id = { 1298428, 1298437 }, kind = "adds", level = 2, act = "A tank each; everyone else 15 yd from them.", src = "log",
						text = "Air phase, in 8 of 30 kills: two guards, a tank each. Ignite Weapon (from about 2:42, every 23 s) hits within about 7 yd and Blast Nova (5 s cast, from about 3:04, every 41 s) within about 5 yd: everyone else 15 yd from them. 9 deaths. Blast Nova was not interrupted in the logs." },
					{ key = "whelps", name = "Whelps", kind = "adds", level = 1, roles = "dps", act = "Kill the whelps; do not pull them early.", src = "log",
						text = "Waves at about 2:00-2:45, 3:40-4:25 and 4:50-5:50; their melee killed 17. Kills that pulled whelps before the air phase took a third more damage on the ground: leave the eggs alone early." },
					{ key = "roar", name = "Bellowing Roar", id = { 22686, 18431 }, kind = "fear", level = 2, act = "Fear: Tremor Totem, Fear Ward. Back to her side after.", src = "log",
						text = "Last phase, first at about 5:45, then every 19-23 s: fears about 26 of 40 players for 3 s, and Lava Eruption follows 1 s later for about 3,000 on 5 of them (25 deaths). It is a single hit, not a patch that stays on the floor. Top players up before each roar; Tremor Totem, Fear Ward." },
					{ key = "tail", name = "Tail Sweep", id = 15847, kind = "move", level = 1, act = "Stand at her side, not behind.", src = "log",
						text = "Ground phases, every 19 s from 0:20: hits behind her (guides: with a knockback into the whelp caves). In the 8 s after a Bellowing Roar it hits 4 players as a rule, against 1 otherwise. Stand at her sides, not behind." },
					{ key = "buffet", name = "Wing Buffet", id = 18500, kind = "frontal", level = 1, roles = "tank", act = "Knockback in front of her.", src = "log",
						text = "First ground phase, every 24 s from 0:17: a knockback in front of her." },
					{ key = "knock", name = "Knock Away", id = 19633, kind = "tank", level = 1, roles = "tank", act = "Guides: second tank ready.", src = "log",
						text = "Last phase, from about 6:13, every 32 s. Guides: a knockback that lowers the tank's threat; have a second tank ready. In the logs it killed nobody." },
				},
				tips = {
					all = { "On the ground stand at her sides: never in front (Flame Breath, Cleave, Wing Buffet: stay more than 50 degrees off the line she faces) or behind (Tail Sweep). Nobody but the tank in front at the pull.",
						"Air phase (guides: from 65 %; her first Fireball comes at about 2:39): 10 yd apart, and out of her line when she takes a deep breath.",
						"Last phase (from about 40 %): after each fear she turns, so get back to her side at once." },
					tank = { "One tank took her all fight in the logs. If Lair Guards land, each needs a tank." },
					healer = { "The air phase costs the most healing (a Fireball every 3 s, about 3 minutes; 98 s in the fastest kill). In the last phase, top everyone before each Bellowing Roar." },
					dps = { "Do not pull whelps before the air phase. Melee kill whelps and Lair Guards while she flies." },
				},
				timers = {
					{ at = 16.8, text = "First Flame Breath", tip = "Only the tank in front of her.", level = 1 },
				},
			},
		},
	},
}

---------------------------------------------------------------------------------------------------
-- Uppslag
---------------------------------------------------------------------------------------------------
local R = {}
ns.Raids = R

local byKey, byRaid, byEncounter, byMap = {}, {}, {}, {}
for _, raid in ipairs(ns.RAIDS) do
	byRaid[raid.key] = raid
	if raid.map then byMap[raid.map] = raid end
	for _, boss in ipairs(raid.bosses) do
		boss.raid = raid
		byKey[boss.key] = boss
		if boss.encounter then byEncounter[boss.encounter] = boss end
	end
end

function R:All() return ns.RAIDS end
function R:ByKey(key) return byRaid[key] end
function R:Boss(key) return byKey[key] end

local function norm(s)
	-- Typografiska apostrofer (U+2018, U+2019) och grav accent räknas som en vanlig apostrof
	return (ns.trim(s):lower():gsub("\226\128[\152\153]", "'"):gsub("`", "'"))
end

-- Bossen för ett encounter-ID (ur datan, eller ett som spelet har rapporterat förut) eller ett namn.
-- Namnet matchar om det är ett av bossens namn, eller om det innehåller ett av dem som hela ord.
function R:Find(id, name)
	if type(id) == "number" then
		if byEncounter[id] then return byEncounter[id] end
		local key = ns.db and ns.db.encounters and ns.db.encounters[id]
		if key and byKey[key] then return byKey[key] end
	end
	if type(name) ~= "string" or name == "" then return nil end
	local n = norm(name)
	local best, bestLen = nil, 0
	for _, raid in ipairs(ns.RAIDS) do
		for _, boss in ipairs(raid.bosses) do
			for _, alias in ipairs(boss.names) do
				if n == alias then return boss end
				local a, b = n:find(alias, 1, true)
				if a and #alias > bestLen then
					-- Hela ord: "anara" ska inte träffa inuti ett annat ord
					local before = a == 1 or not n:sub(a - 1, a - 1):find("%a")
					local after = b == #n or not n:sub(b + 1, b + 1):find("%a")
					if before and after then best, bestLen = boss, #alias end
				end
			end
		end
	end
	return best
end

-- Raiden för en instans: kartans ID först (språkoberoende), annars namnet
function R:Instance(name, map)
	if type(map) == "number" and byMap[map] then return byMap[map] end
	if type(name) ~= "string" or name == "" then return nil end
	local n = norm(name)
	for _, raid in ipairs(ns.RAIDS) do
		for _, zone in ipairs(raid.zones) do
			if n == zone or n:find(zone, 1, true) then return raid end
		end
	end
	return nil
end

function R:Ability(boss, key)
	for _, a in ipairs(boss.abilities) do
		if a.key == key then return a end
	end
	return nil
end

-- Vad du gör, på en rad: för varningsrutan mitt i en fight. Den långa texten hör hemma i bossfliken.
-- Saknas raden används textens första mening.
function R:Act(ability)
	if type(ability.act) == "string" and ability.act ~= "" then return ability.act end
	local text = type(ability.text) == "string" and ability.text or ""
	local first = text:match("^(.-[%.!?])%s") or text
	if #first > 110 then first = first:sub(1, 107) .. "..." end
	return first
end

-- Alla spell-ID:n för en förmåga, som lista
function R:IDs(ability)
	if type(ability.id) == "table" then return ability.id end
	if type(ability.id) == "number" then return { ability.id } end
	return {}
end

-- Är förmågan påslagen (inte avstängd av dig)?
function R:Enabled(boss, ability)
	return not (ns.db and ns.db.off and ns.db.off[boss.key .. ":" .. ability.key])
end

function R:SetEnabled(boss, ability, on)
	ns.db.off[boss.key .. ":" .. ability.key] = (not on) and true or nil
	ns.fire("ABILITIES_CHANGED")
end

-- Angår förmågan (eller en timer, eller en signal) din roll?
function R:ForRole(entry, role)
	if not entry.roles then return true end
	return entry.roles == (role or ns.role())
end

-- Bossens signal med en viss nyckel
function R:Signal(boss, key)
	for _, s in ipairs(boss and boss.signals or {}) do
		if s.key == key then return s end
	end
	return nil
end

-- Förmågan vars namn står i en text (bossens emote eller viskning), eller nil
function R:Match(boss, text)
	if not boss or type(text) ~= "string" then return nil end
	local t = text:lower()
	local best, bestLen = nil, 0
	for _, a in ipairs(boss.abilities) do
		local n = a.name:lower()
		if #n > bestLen and t:find(n, 1, true) then best, bestLen = a, #n end
	end
	return best
end

-- Taktiken för en roll: de gemensamma raderna först, sedan rollens
function R:Tips(boss, role)
	local out = {}
	local tips = boss.tips or {}
	for _, line in ipairs(tips.all or {}) do table.insert(out, line) end
	for _, line in ipairs(tips[role or ns.role()] or {}) do table.insert(out, line) end
	return out
end

-- Spell-ID -> { boss, ability } för alla förmågor (bygger en gång)
local spellIndex
function R:BySpell(id)
	if not spellIndex then
		spellIndex = {}
		for _, raid in ipairs(ns.RAIDS) do
			for _, boss in ipairs(raid.bosses) do
				for _, a in ipairs(boss.abilities) do
					for _, sid in ipairs(R:IDs(a)) do
						if not spellIndex[sid] then spellIndex[sid] = { boss = boss, ability = a } end
					end
				end
			end
		end
	end
	return spellIndex[id]
end

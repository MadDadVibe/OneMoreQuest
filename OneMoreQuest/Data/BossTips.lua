-- One More Quest: up to three short tips per boss for the Dungeon Check (decision 1016, MadDadVibe 2026-12-26: "pro Boss
-- die Kurzform in 3 Bulletpoints, was man beachten muss"). Raids and the endgame dungeons only; levelling dungeons have
-- no tips. Key: creature id, or the boss name for a boss whose id is not known (Sonya Darkhallow).
-- Sources (read 2026-12-26): Hyjal Summit mmonerds.com + leprestore.com (post-nerf, December 16-17 hotfixes); Barrow Deeps
-- conquestcapped.com, leprestore.com, metammo.com (spell texts), theforeverguides.com (Umbrinoth); Blackmaw Hold
-- wowhead.com/forever guide; Shaper's Terrace warcrafttavern.com. Classic bosses (Onyxia, Blackrock, Dire Maul, Scholomance,
-- Stratholme): the classic fights; only bosses whose mechanics are well known, the rest is left out on purpose.
local ADDON, OMQ = ...
OMQ = _G.OneMoreQuest
local T = {}
OMQ.BossTips = T

-- Onyxia's Lair
T[10184] = {
    "Tank her sideways: never stand at her head (Flame Breath) or tail (Tail Sweep).",
    "65-40 %: she flies. Kill the whelps, leave her line when she starts Deep Breath.",
    "Below 40 %: Bellowing Roar fears everyone (Fear Ward, Tremor Totem), stay off the lava cracks.",
}

-- Hyjal Summit
T[249790] = {   -- Bandalar
    "The tank turns him away from the raid: Wild Slash is a 15 yard cone.",
    "Kill each Treant wave (Force of Nature) on the boss, dispel Entangling Roots.",
    "Heaven's Wrath: marked players run 10 yards away from the group before it explodes.",
}
T[250081] = {   -- Time-Lost Battalion
    "Vaelorian, Basaltus, Astraea: the next joins at 50 %, the current one leaves at 35 %.",
    "Spread 10 yards (Chaotic Attack), face Basaltus into a wall (Boulder Toss).",
    "Break Astraea's Prismatic Aegis fast; dispel Fel Kindling and Arcane Bloom at the edge.",
}
T[250070] = {   -- Old Gloomlurker
    "Fog: you see only about 20 yards. Place world markers before the pull.",
    "Mournful Blow knocks the tank back and wipes threat: the off-tank stands close.",
    "A Mist-Forgotten Horror comes about every 40 s: a team kills it and comes back.",
}
T[250077] = {   -- Kathris the Haunted
    "Interrupt every Shriek, remove the curses fast.",
    "Shrouding Bolt: swap tanks, a second bolt hits twice as hard.",
    "Ghost waves at 30, 20 and 10 %: marked players stack in a corner; stun, slow and AoE the ghosts.",
}
T[253861] = {   -- Elder Minderel
    "Heal Ala'ro the bear to full only after both Huntresses are dead.",
    "Never let the Druid of the Claw reach a tank or healer: chain stuns until it dies.",
    "Crystallize freezes him: use fire damage. Remove Enfeeble within 10 s.",
}
T[250082] = {   -- Council of Thorns
    "Four druids share one health bar: cleave, and stop hitting a druid in Barkskin.",
    "Interrupt every Tranquility (Mave Whisperwind); Tranquilizing Shot on Baelin's enrage.",
    "Leave Hurricane at once; a tank grabs the Treants before they reach the healers.",
}
T[250076] = {   -- Ancient of Decay
    "Mycosis: go to the dispel spot; priests, paladins and shamans cure it, druids can't.",
    "Putrefaction: the whole raid turns together onto clean ground.",
    "Swap tanks at 2 Rotting Breath stacks, step away from the fungi (Spore Explosion).",
}
T[257638] = {   -- Sylvestris Dusksong
    "She and the Stormwraith share one health pool.",
    "Spread 10 yards (Ricochet), walk out of Rain of Arrows.",
    "Remove Ruination within 15 s or it kills; a tank cooldown on every Charged Shot.",
}
T[250075] = {   -- Gharalis the Abyssal
    "Pull the fish off the three pearls and put the pearls on the stands (about 1 min each).",
    "Swap tanks on Vicious Bite; Reeking Miasma: jump into the water, leave before it boils.",
    "At 0 % Kathris jumps out: the off-tank grabs her, burn her to 40 %.",
}
T[249787] = {   -- Anara Chillwind
    "Starfall lands where you stood when the cast ended: move the raid together.",
    "Lunar and Umbral Mark: walk to the edge before the dispel.",
    "Umbral voids pull in within 20 yards and kill on touch; keep her in her area or she resets.",
}
T[250074] = {   -- Tracker Stillwind
    "Tank in the middle of the platform: being pushed off the edge kills.",
    "Step off Freezing Arrow traps before they arm (3 s), sidestep Multi-Shot.",
    "Pierce Armor: swap tanks. Heal Serrated Barb targets at once.",
}
T[250078] = {   -- Nythus the Dreambound
    "Face him away (Breath of Decay), swap tanks every 2 stacks.",
    "Emerald Lightning jumps: melee in groups of 2-3, ranged spread 10-12 yards.",
    "Kill Crushing Brambles before the cast ends; Dreamless Waking: all cooldowns.",
}
T[250079] = {   -- The Wild King (Valdrus Blackthorne)
    "Raven form fears (Tremor Totem), Lizard charges (spread), Spider cocoons (stack, AoE).",
    "Wild Spirits fixate a player: run it through the boss, kill it before the next form.",
    "Dire Laceration halves healing: swap tanks. Healers save mana for Wild Form.",
}

-- Barrow Deeps
T[259867] = {   -- Chillhowl
    "Bitter Cold stacks never fall off: swap tanks at 8-10 stacks.",
    "Run away from Frigid Squall.",
    "Move out of Blizzard and Stalagmite Upheaval.",
}
T[259904] = {   -- Elder Tangleclaw
    "Kill the totems in this order: Fire, Wind, Water, Earth.",
    "Wind totem stacks melee haste on him, Water totem encases a player.",
    "Totemic Resurgence brings them back: save cooldowns for all four at once.",
}
T[259902] = {   -- Khalith the Dreadspinner
    "Fights with Broodweaver Arrax (Life Mate): kill both together.",
    "Tank Arrax, keep Khalith slowed.",
    "Cleanse Ruinous Blight: it is most of the raid damage.",
}
T[259866] = {   -- Well of Sorrow
    "Enrage after 5 minutes: full damage from the pull.",
    "Clear your Power Overwhelming stacks in the green pools.",
    "Heal through Merciless Flood.",
}
T[259907] = {   -- Amethrax
    "Taunt after every Crystal Breaker.",
    "Tank with the back to the wall, walk away from the giant crystal.",
    "Heal through Geode Pulse.",
}
T[259911] = {   -- Del'lynar Songwood
    "Three players soak each Arcane Orb.",
    "Inexorable Advance: run to the opposite wall, leave the Overflowing Mana pools.",
    "Time Stop stuns the raid for 12 s; the kill comes below 10 %.",
}
T[259905] = {   -- Ravus and Darlissa
    "They share one health bar: keep them more than 30 yards apart.",
    "Stop every player charmed by Primal Attraction before they reach their soulmate.",
    "Kill the followers: a boss enrages at 7.",
}
T["Sonya Darkhallow"] = {
    "Swap tanks on Shadow Strike.",
    "The room goes dark at 75, 50 and 25 %.",
    "Burst the Avatar of Vengeance at about 20 %. Resurrect her body to open the way to Umbrinoth.",
}
T[259913] = {   -- Umbrinoth (hidden)
    "At least five players share Infernal Slash in front of him.",
    "Dispel Mark of Doom away from others; Mark of Chaos leaves flames that become an Infernal.",
    "Berserk at about 8:30: kill the imps of the Nether Tear, leave Rain of Chaos.",
}

-- Blackmaw Hold
T[247195] = { "Kill the Flesh Maggots fast, they have little health.", "Intimidating Roar fears: Tremor Totem or Fear Ward on the healer." }
T[247206] = { "Clear the area before the pull.", "Imps! gives him 99 % less damage taken: kill the three imps first." }
T[247198] = { "Kill the four Legashi Ritualists first: each takes 25 % off Profane Bulwark.", "Watch his patrol; ranged and healer stay out of melee (Trample, Stomp)." }
T[247231] = { "Talk to Elder Bramblesnap to start.", "Kill the three Profane Totems while the tank holds the Ethereal Beasts.", "Phase 2 after the totems: little health, finish him fast." }
T[247207] = { "Kill Clawbert first, then the Behemoth.", "After eating Clawbert it casts Lightning Bolt and a whirlwind: move out." }
T[247209] = { "Focus the boss, then kill the two Feral Spirits: they stay after his death." }
T[247234] = { "He is down a hole in Clawbert's room.", "Move away from players marked by Nightmare Detonation; group heal during the cast.", "The tank moves him out of Crimson Wrest pools." }

-- Shaper's Terrace
T[253201] = { "Clear the adds in the arena first.", "He fears the party: Tremor Totem helps." }
T[262297] = { "The tank pulls it away from the group: Frost Nova plus Cone of Cold." }
T[261974] = { "Clear the fire elementals first; Fire Resistance Aura helps." }
T[261813] = { "Poisons the whole party: Poison Cleansing Totem, cure or heal through." }
T[262081] = { "Spread out: Chain Lightning jumps between players." }
T[261812] = { "Interrupt its lightning casts; nature resistance helps." }
T[272561] = { "Poisons the tank and hits hard around itself: healers be ready." }
T[261811] = { "Fights with Izha'Rel (ice): kill Tor'Rel (fire) first, then Izha'Rel." }
T[262127] = { "Never stand behind her: tail attack.", "She charges random players: stay together at her side." }
T[261809] = { "Crystals change her: blue gives Blizzard, yellow Chain Lightning.", "Move out of the stun area around her." }

-- Blackrock Depths
T[9018] = { "Psychic Scream fears: Fear Ward or Tremor Totem.", "Dispel Shadow Word: Pain, watch your mana (Mana Burn)." }
T[9027] = { "Whirlwind: melee step out.", "Mortal Strike on the tank: heal ahead." }
T[9031] = { "Dispel her curses (Curse of Tongues, Curse of Weakness)." }
T[9032] = { "Paralyzing poison: cure poison at once." }
T[9024] = { "Kill his Searing Totem; interrupt Molten Blast." }
T[9017] = { "Fire resistance helps (Fire Storm).", "Mighty Blow knocks back: tank with the back to a wall." }
T[9033] = { "At about 30 % his Anvilrage reinforcements run in: save cooldowns, AoE and CC." }
T[8983] = { "Clear the golems of his room first: he wakes them.", "Interrupt Chain Lightning." }
T[9502] = { "Fireball Volley hits the group; Mighty Blow knocks back the tank." }
T[9156] = { "Burning Spirits run to him and make him stronger: kill or slow them on the way." }
T[9938] = { "War Stomp stuns everyone close.", "Fight him away from the fire statues of the hall." }
T[9019] = { "Princess Moira heals him: CC or interrupt her, don't kill her for the Alliance quest.", "Hand of Thaurissan stuns: heal through it." }

-- Dire Maul
T[11496] = { "Kill the guards of the five crystals to drop his force field.", "Kill the Eyes of Immol'thar as they spawn." }
T[11486] = { "Whirlwind: melee step out.", "Counterspell locks a caster's school: spread the casts." }
T[11501] = { "Cho'Rush the Observer joins: tank or CC him apart.", "War Stomp and Mortal Strike: watch the tank's health.", "Leave the other named ogres alive for the full Tribute chest." }

-- Lower and Upper Blackrock Spire
T[9236] = { "Dispel Hex, decurse Curse of Blood." }
T[9568] = { "At about 50 % two Bloodaxe Veterans run in: tank or CC them." }
T[9816] = { "Kill all Blackhand Incarcerators in the room first: that frees him.", "Fire Nova and Flame Buffet: fire resistance helps." }
T[10264] = { "Stepping on eggs hatches whelps: walk carefully.", "Waves of whelps and handlers come before Solakar." }
T[10339] = { "Waves of dragonkin come first in the arena.", "Tank Gyth with his back to a wall: breath cones." }
T[10429] = { "Whirlwind, Cleave and Mortal Strike: melee step out of the Whirlwind." }
T[10430] = { "Terrify fears: Fear Ward or Tremor Totem.", "Flamebreak knocks back: tank with the back to a wall." }
T[10363] = { "Pull his two Chromatic Elite Guards apart (off-tank or CC).", "Conflagration disorients the tank: a second tank takes over.", "Move out of Flamestrike." }

-- Scholomance
T[10503] = { "She splits into illusions: AoE them down, then find the real one.", "Decurse Curse of Blood." }
T[11622] = { "Knock Away: tank with the back to a wall." }
T[10508] = { "Frostbolt Volley and Chill Nova: frost resistance helps.", "Fear: Fear Ward or Tremor Totem." }
T[11261] = { "He frenzies at low health: Tranquilizing Shot or burst." }
T[1853] = { "Shadow Portal sends a player into a side room with adds: fight your way back.", "Dispel his Curse of the Darkmaster; he hits hard with Arcane Missiles." }

-- Stratholme
T[10997] = { "Kill the Crimson Riflemen he calls, they hit hard together." }
T[10811] = { "Fire Nova around him: melee watch your health." }
T[10812] = { "Domination mind controls a player: CC that player.", "Psychic Scream fears: Fear Ward or Tremor Totem." }
T[10436] = { "Possess takes over a player: burst her until the player is free." }
T[10437] = { "Cure the poison, kill the Crypt Scarabs; Encasing Webs root players." }
T[10438] = { "Interrupt Frostbolt; Ice Tomb freezes a player." }
T[10439] = { "Knockout and Trample: tank with the back to a wall.", "After his death a wave of undead runs in: be ready to AoE." }
T[10440] = { "Kill the skeletons of Raise Dead fast: Death Pact heals him from them.", "Unholy Aura hurts everyone close: shadow resistance helps." }

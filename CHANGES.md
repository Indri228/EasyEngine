# Easy Engine

Easy Engine is a modified version of Psych Engine 1.0.4 by Shadow Mario, Riveren and contributors
(https://github.com/ShadowMario/FNF-PsychEngine), used under the Apache License 2.0 (see LICENSE).

## Changes

- Renamed to Easy Engine, own save folder, intro text and version line
- New menu music
- New logo, icon and green loading screen
- Base game songs and video playback always included
- Zhekan222 added to the credits
- Green menus (recoloured menu images and colours)
- Mods made for Codename Engine run without converting them: songs, charts, weeks, characters, stages, events, song scripts. Their own menu scripts are not supported.
- TAB in the main menu: choice of the mod to play (Psych and Codename mods in one list). Option "All Mods at Once" brings back the Psych way.
- Menu scripts, own menus, window title and icon for mods (data/states, data/easy.json).
- Discord status of Easy Engine's own application.
- The secret of the loading screen (press Enter 5 times) is the black cat now, Pessy and her achievement are removed.
- Russian language: translation, Russian letters in vcr.ttf and in the menu alphabet, Russian menu pictures.
- CyberDog achievement.
- The update check looks at the Easy Engine page instead of Psych Engine.
- Fixed: `i++` in HScript functions did nothing, so arrows of some mods stuck together after an effect.
- Fixed: the Change Stage event of Codename mods moved characters away and the camera left the background.
- Fixed: texts of menus sometimes turned into thin lines.
- New list of the editors (key 7): green style, icons, Russian, mouse.
- Chart editor: bigger panels, green theme, Russian.
- Chart editor: small stage in the corner, the singers follow the notes.
- All the other editors: the same green look and Russian translation.
- Codename mods: a script can change the size of the game (960x720), own game over scripts, data/global.hx, videos that end while the next one is starting.
- With a mod chosen only its songs are in Story Mode and Freeplay, the original ones are there without mods.
- Results screen after a song or a week: hits, misses, best combo, accuracy, grade.
- Green transitions between the menus, the black fade is still in the options.
- Freeplay: search (TAB) and favorite songs (F).
- A zip or a folder with a mod can be dropped on the window of the game to install it.
- Codename Engine mods: arrow pictures without a layout file, shared script variables, default function parameters, stage scripts after a stage change and more script functions work; a missing layout file no longer crashes the game.
- Optimization: arrows of different colors are drawn together, rating pictures share one picture and are removed after use, charts with thousands of notes load without checking every note against all others
- Loading: pause music, characters, week pictures and everything a song needed last time are loaded by several threads on the loading screen
- GPU caching is on by default (about half of the memory), it can be turned off in the graphics settings
- The frame rate can be set up to 520 in the graphics settings
- Practice: a part of the song repeats at a chosen speed (pause menu)
- Mods menu: size, time played, deleting a mod to the recycle bin
- Statistics of the player (TAB in the achievements)
- Script errors have an explanation, the line of the code and a copy button (F1)
- F6 in a song starts changed scripts again without restarting the song
- New Year look of the achievements and options buttons and of the update message, snow and snowdrifts in the main menu from December 1 to January 14
- Fixed: runHaxeCode that ended with a list of objects (camera filters for example) broke the rest of the Lua function
- On the first start the game takes the language of the computer if there is a translation (Russian, Portuguese), English if there is not
- Fixed: the game did not start from a folder with Russian letters in its path

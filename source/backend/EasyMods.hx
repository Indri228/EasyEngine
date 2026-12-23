package backend;

import flixel.FlxState;
import openfl.Lib;
import openfl.text.TextField;
import openfl.text.TextFormat;
import lime.graphics.Image;
import states.ModState;

#if HSCRIPT_ALLOWED
import psychlua.HScript;
import crowplexus.hscript.Expr.Error as IrisError;
import crowplexus.hscript.Printer;
#end

/**
 * Easy Engine: things a mod can do outside of songs. The ideas come from Codename Engine, the code is our own.
 *
 * data/easy.json                    - window title, window icon, hide the base game songs
 * data/states/<State>.hx            - adds to an existing menu
 * data/states/replace/<State>.hx    - replaces an existing menu completely
 * data/states/<AnyName>.hx          - a new menu, opened with openMenu('AnyName')
 *
 * Folders are checked in this order: first enabled mod, mods with "runsGlobally", the mods folder itself.
 */
#if HSCRIPT_ALLOWED @:access(crowplexus.iris.Iris) #end
class EasyMods
{
	public static var hideBaseSongs(default, null):Bool = false;

	// these are not menus, or must never be blocked by a mod
	static final notReplaceable:Array<String> = ['PlayState', 'LoadingState', 'ModState', 'ErrorState', 'FlashingState'];
	static final notScriptable:Array<String> = ['PlayState', 'LoadingState', 'ModState'];

	static var defaultTitle:String = null;
	static var curTitle:String = null;
	static var curIcon:String = null;
	static var brokenScripts:Map<String, Float> = [];

	public static function init()
	{
		defaultTitle = curTitle = Lib.application.window.title;
		FlxG.signals.preStateSwitch.add(closeScripts);
		FlxG.signals.preStateCreate.add(onStateStart);
		FlxG.signals.postStateSwitch.add(function() callOnScripts(['onCreatePost', 'postCreate']));
		FlxG.signals.postUpdate.add(function()
		{
			if(!updatedThisFrame) return;
			updatedThisFrame = false;
			callOnScripts(['onUpdatePost', 'postUpdate'], [FlxG.elapsed]);
		});
	}

	// ---------------- START OPTIONS (to test a mod faster) ----------------
	// EasyEngine.exe -song "Song Name" -diff hard -time 30 -botplay -nopause
	public static function hasArg(name:String):Bool
		return #if sys Sys.args().contains(name) #else false #end;
	public static function getArg(name:String):String
	{
		#if sys
		var index:Int = Sys.args().indexOf(name);
		if(index >= 0) return Sys.args()[index + 1];
		#end
		return null;
	}

	static var startedFromArgs:Bool = false;
	public static function playSongFromArgs():Bool
	{
		var song:String = getArg('-song');
		if(startedFromArgs || song == null) return false;
		startedFromArgs = true;
		if(FlxG.sound.music == null) FlxG.sound.playMusic(Paths.music('freakyMenu'), 0);
		if(!playSong(song, getArg('-diff'))) return false;
		var time:Null<Float> = Std.parseFloat(getArg('-time') != null ? getArg('-time') : '0');
		if(time > 0) PlayState.startOnTime = time * 1000;
		return true;
	}

	// ---------------- FILES ----------------
	static function getFolders():Array<String>
	{
		var folders:Array<String> = [];
		#if MODS_ALLOWED
		var enabled:Array<String> = Mods.parseList().enabled;
		if(enabled.length > 0) folders.push(Paths.mods(enabled[0] + '/'));
		for (mod in enabled)
		{
			var folder:String = Paths.mods(mod + '/');
			if(folders.contains(folder)) continue;

			var pack:Dynamic = Mods.getPack(mod);
			if(pack != null && pack.runsGlobally) folders.push(folder);
		}
		folders.push(Paths.mods());
		#end
		return folders;
	}

	static function findFiles(file:String):Array<String>
		return [for (folder in getFolders()) if(FileSystem.exists(folder + file) && !CodenameMods.isCodename(folder.substring(Paths.mods().length, folder.length - 1))) folder + file]; // menu scripts of Codename Engine need its own menus

	static function stateName(cls:Class<Dynamic>):String
		return Type.getClassName(cls).split('.').pop();

	// ---------------- WINDOW & BASE SONGS ----------------
	public static function loadConfig()
	{
		var title:String = defaultTitle;
		var icon:String = null;
		hideBaseSongs = false;

		var files:Array<String> = findFiles('data/easy.json');
		if(files.length > 0)
		{
			try
			{
				var data:Dynamic = tjson.TJSON.parse(File.getContent(files[0]));
				if(data.windowTitle != null) title = Std.string(data.windowTitle);
				hideBaseSongs = (data.hideBaseSongs == true);
				if(data.windowIcon != null)
				{
					var path:String = files[0].substr(0, files[0].length - 'data/easy.json'.length) + 'images/' + data.windowIcon + '.png';
					if(FileSystem.exists(path)) icon = path;
					else showError('${files[0]}: no such file: $path');
				}
			}
			catch(e:Dynamic) showError('${files[0]}: $e');
		}

		if(title != curTitle)
		{
			curTitle = title;
			Native.setWindowTitle(title);
		}
		if(icon != curIcon)
		{
			curIcon = icon;
			var path:String = icon != null ? icon : Paths.getSharedPath('images/easyIcon.png');
			var image:Image = FileSystem.exists(path) ? Image.fromFile(path) : null;
			if(image != null) Lib.application.window.setIcon(image);
		}
	}

	// ---------------- CHOICE OF A MOD ----------------
	public static function openModSwitch(state:FlxState, onClose:Void->Void):Bool
	{
		if(ClientPrefs.data.allModsAtOnce) return false;
		state.openSubState(new substates.ModSwitchSubState(onClose));
		return true;
	}

	// "TAB - Mods: name" in the corner of the main menu
	public static function addModLabel(state:FlxState)
	{
		#if MODS_ALLOWED
		if(ClientPrefs.data.allModsAtOnce) return;
		var folder:String = Mods.getChosenMod();
		var pack:Dynamic = folder.length > 0 ? Mods.getPack(folder) : null;
		var name:String = folder.length < 1 ? Language.getPhrase('mod_switch_none', 'No mods') : (pack != null && pack.name != null ? Std.string(pack.name) : folder);
		var label:FlxText = new FlxText(0, FlxG.height - 24, FlxG.width - 12, Language.getPhrase('mod_switch_label', 'TAB - Mod: {1}', [name]), 16);
		label.setFormat(Paths.font('vcr.ttf'), 16, 0xFFC6FF4A, RIGHT, FlxTextBorderStyle.OUTLINE, FlxColor.BLACK);
		label.scrollFactor.set();
		state.add(label);
		#end
	}

	// ---------------- MENUS ----------------
	static function findReplacement(name:String):String
	{
		var path:String = findFiles('data/states/replace/$name.hx')[0];
		if(path == null || (brokenScripts.exists(path) && brokenScripts.get(path) == getTime(path))) return null; // a broken menu is skipped until its file changes
		return path;
	}

	static function getTime(path:String):Float
		return FileSystem.stat(path).mtime.getTime();

	inline public static function isReplaced(name:String):Bool
		return #if HSCRIPT_ALLOWED findReplacement(name) != null #else false #end;

	// called on every menu change, gives back the menu of the mod if it has one
	public static function swapState(next:FlxState):FlxState
	{
		#if HSCRIPT_ALLOWED
		if(next == null || next == FlxG.state) return next;
		var cls = Type.getClass(next);
		var name:String = stateName(cls);
		if(notReplaceable.contains(name) || findReplacement(name) == null) return next;
		return new ModState(name, cls);
		#else
		return next;
		#end
	}

	public static function openMenu(name:String)
	{
		MusicBeatState.switchState(switch(name.toLowerCase().trim())
		{
			case 'title': new states.TitleState();
			case 'main', 'main_menu', 'mainmenu': new states.MainMenuState();
			case 'story', 'story_mode', 'storymode': new states.StoryMenuState();
			case 'freeplay': new states.FreeplayState();
			case 'mods': new states.ModsMenuState();
			case 'credits': new states.CreditsState();
			#if ACHIEVEMENTS_ALLOWED
			case 'achievements', 'awards': new states.AchievementsMenuState();
			#end
			case 'options':
				options.OptionsState.onPlayState = false;
				new options.OptionsState();
			default: new ModState(name);
		});
	}

	public static function playSong(song:String, ?difficulty:String = null):Bool
	{
		PlayState.isStoryMode = false;
		WeekData.reloadWeekFiles(false);
		var folder:String = Paths.formatToSongPath(song);
		var found:Bool = false;
		for (i => weekName in WeekData.weeksList)
		{
			var week:WeekData = WeekData.weeksLoaded.get(weekName);
			for (songData in week.songs)
			{
				if(Paths.formatToSongPath(songData[0]) != folder) continue;
				PlayState.storyWeek = i;
				WeekData.setDirectoryFromWeek(week);
				Difficulty.loadFromWeek(week);
				found = true;
				break;
			}
			if(found) break;
		}
		if(!found) Difficulty.resetList();

		var diff:Int = -1;
		var wanted:String = (difficulty != null ? difficulty : Difficulty.getDefault()).toLowerCase();
		for (i => name in Difficulty.list) if(name.toLowerCase() == wanted) diff = i;
		if(diff < 0) diff = 0;

		try
		{
			backend.Song.loadFromJson(Highscore.formatSong(folder, diff), folder);
			PlayState.storyDifficulty = diff;
		}
		catch(e:Dynamic)
		{
			showError('playSong: cannot load "$song" ($wanted): $e');
			return false;
		}

		@:privateAccess
		if(PlayState._lastLoadedModDirectory != Mods.currentModDirectory) Paths.freeGraphicsFromMemory();
		LoadingState.prepareToSong();
		LoadingState.loadAndSwitchState(new PlayState());
		#if (MODS_ALLOWED && DISCORD_ALLOWED)
		DiscordClient.loadModRPC();
		#end
		return true;
	}

	// ---------------- SCRIPTS ----------------
	static var updatedThisFrame:Bool = false;
	#if HSCRIPT_ALLOWED
	static var scripts:Array<HScript> = [];
	#end

	static function onStateStart(state:FlxState)
	{
		loadConfig();
		#if HSCRIPT_ALLOWED
		if(Std.isOfType(state, ModState))
		{
			var menu:ModState = cast state;
			var path:String = menu.original != null ? findReplacement(menu.name) : findFiles('data/states/${menu.name}.hx')[0];
			if(path == null)
			{
				if(menu.original == null) showError('Menu not found: data/states/${menu.name}.hx');
				menu.failed = true;
			}
			else if(!loadScript(path, state))
			{
				brokenScripts.set(path, getTime(path));
				menu.failed = true;
			}
			return;
		}

		var className:String = Type.getClassName(Type.getClass(state));
		var name:String = className.split('.').pop();
		if(!Std.isOfType(state, MusicBeatState) || notScriptable.contains(name) || className.startsWith('states.editors.')) return;
		for (path in findFiles('data/states/$name.hx')) loadScript(path, state);
		#end
	}

	#if HSCRIPT_ALLOWED
	static function loadScript(path:String, state:FlxState):Bool
	{
		var script:HScript = null;
		try
		{
			script = new HScript(null, path, null, true);
			cast(script.interp, CustomInterp).parentInstance = state;
			script.set('game', state);
			script.set('state', state);
			script.set('debugPrint', function(text:Dynamic, ?color:Int) showError(Std.string(text), color == null ? 0xFFFFFF : color));
			script.set('openMenu', openMenu);
			script.set('playSong', playSong);
			script.set('playSound', function(name:String, ?volume:Float = 1) return FlxG.sound.play(Paths.sound(name), volume));
			script.set('playMusic', function(name:String, ?volume:Float = 0.7, ?bpm:Float = 0)
			{
				FlxG.sound.playMusic(Paths.music(name), volume);
				if(bpm > 0) Conductor.bpm = bpm;
			});
			var classes:Array<Dynamic> = [EasyMods, MusicBeatState, ModState, Mods, Language, CoolUtil, Difficulty, Highscore, WeekData, LoadingState,
				states.TitleState, states.MainMenuState, states.StoryMenuState, states.FreeplayState, states.CreditsState, states.ModsMenuState, options.OptionsState];
			for (cls in classes) script.set(stateName(cls), cls);
			#if ACHIEVEMENTS_ALLOWED script.set('AchievementsMenuState', states.AchievementsMenuState); #end
			script.set('Song', backend.Song);
			script.set('FlxGroup', FlxTypedGroup);
			script.set('FlxSpriteGroup', FlxTypedSpriteGroup);
			script.set('FlxFlicker', flixel.effects.FlxFlicker);
			script.set('FlxBackdrop', flixel.addons.display.FlxBackdrop);
			script.set('FlxTransitionableState', FlxTransitionableState);
			script.execute();
			scripts.push(script);
			return true;
		}
		catch(e:IrisError) { showError('$path: ${Printer.errorToString(e, false)}'); }
		catch(e:Dynamic) { showError('$path: $e'); }

		if(script != null) try script.destroy() catch(e:Dynamic) {}
		return false;
	}
	#end

	public static function onUpdate(elapsed:Float)
	{
		updatedThisFrame = true;
		callOnScripts(['onUpdate', 'update'], [elapsed]);
	}

	// every callback has the Psych name and the Codename name, a script can use any of them
	public static function callOnScripts(names:Array<String>, ?args:Array<Dynamic>)
	{
		#if HSCRIPT_ALLOWED
		for (script in scripts.copy())
		{
			for (name in names)
			{
				if(script.interp == null || !script.exists(name)) continue;
				try script.call(name, args)
				catch(e:Dynamic) showError('${script.origin}: $name: $e');
				break;
			}
		}
		#end
	}

	static function closeScripts()
	{
		#if HSCRIPT_ALLOWED
		callOnScripts(['onDestroy', 'destroy']);
		for (script in scripts) try script.destroy() catch(e:Dynamic) {}
		scripts = [];
		#end
		updatedThisFrame = false;
	}

	// ---------------- MESSAGES ON SCREEN ----------------
	static var messages:TextField;
	static var lines:Array<{text:String, count:Int}> = [];
	static var hideTimer:haxe.Timer;

	public static function showError(text:String, ?color:Int = 0xFF7A7A)
	{
		trace(text);
		if(Lib.current.stage == null) return;

		if(messages == null)
		{
			messages = new TextField();
			messages.defaultTextFormat = new TextFormat('_sans', 16, 0xFFFFFF);
			messages.selectable = messages.mouseEnabled = false;
			messages.multiline = messages.wordWrap = true;
			messages.background = true;
			messages.backgroundColor = 0x0E1F16;
			messages.autoSize = openfl.text.TextFieldAutoSize.LEFT;
			messages.x = 10;
			messages.y = 50;
		}

		var last = lines[lines.length - 1];
		if(last != null && last.text == text) last.count++;
		else lines.push({text: text, count: 1});
		while(lines.length > 6) lines.shift();
		if(last != null && last.text == text && last.count > 2 && last.count % 60 != 0) return; // the same error on every frame

		messages.width = Math.max(300, Lib.current.stage.stageWidth - 20);
		messages.textColor = color & 0xFFFFFF;
		messages.text = [for (line in lines) line.text + (line.count > 1 ? ' (x${line.count})' : '')].join('\n');
		if(messages.parent == null) Lib.current.stage.addChild(messages);

		if(hideTimer != null) hideTimer.stop();
		hideTimer = haxe.Timer.delay(function()
		{
			lines = [];
			if(messages.parent != null) messages.parent.removeChild(messages);
		}, 8000);
	}
}

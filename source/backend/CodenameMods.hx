package backend;

import haxe.Json;
import haxe.io.Path;
import haxe.xml.Access;
import backend.Song;
import backend.StageData;
import objects.Character;

typedef CodenameSongInfo = {
	var folder:String; // real folder name inside songs/
	var name:String; // name shown in the menus
	var meta:Dynamic;
	var difficulties:Array<String>;
}

typedef CodenameEvent = {
	var name:String;
	var time:Float;
	var params:Array<Dynamic>;
}

/**
 * Easy Engine: runs mods made for Codename Engine without converting them.
 * The files of the mod are only read. The format is described in the Codename Engine source (Apache 2.0), this reader is our own.
 *
 * This class finds the files and turns songs, weeks, characters and stages into the Psych formats.
 * What happens during a song (events, scripts) is in CodenameSong.hx, the stage is in CodenameStage.hx.
 */
class CodenameMods
{
	static var known:Map<String, Bool> = [];
	static var songs:Map<String, Array<CodenameSongInfo>> = [];
	static var weekSprites:Map<String, String> = [];
	static var vocalFiles:Map<String, {player:String, opponent:String}> = [];

	public static function clearCache()
	{
		known = [];
		songs = [];
	}

	// ---------------- FILES ----------------
	public static function isCodename(mod:String):Bool
	{
		#if MODS_ALLOWED
		if(mod == null || mod.length < 1) return false;
		if(known.exists(mod)) return known.get(mod);

		var folder:String = Paths.mods(mod + '/');
		var result:Bool = FileSystem.exists(folder + 'data/config/modpack.ini');
		if(!result)
			for (song in readFolder(folder + 'songs'))
				if(FileSystem.exists('${folder}songs/$song/charts') && FileSystem.isDirectory('${folder}songs/$song/charts'))
				{
					result = true;
					break;
				}
		known.set(mod, result);
		return result;
		#else
		return false;
		#end
	}

	// name and description, like pack.json of Psych mods
	public static function getPack(mod:String):Dynamic
	{
		var ini:Map<String, String> = readIni(mod);
		var pack:Dynamic = {};
		if(ini.exists('NAME')) pack.name = ini.get('NAME');
		if(ini.exists('DESCRIPTION')) pack.description = ini.get('DESCRIPTION');
		if(ini.exists('CLIENT_ID'))
		{
			pack.discordRPC = ini.get('CLIENT_ID');
			pack.discordIcon = ini.get('LOGO_KEY');
		}
		return pack;
	}

	static function readIni(mod:String):Map<String, String>
	{
		var values:Map<String, String> = [];
		for (line in CoolUtil.coolTextFile(getDataPath(mod, 'config/modpack.ini')))
		{
			var split:Int = line.indexOf('=');
			if(split < 1 || line.startsWith(';') || line.startsWith('#')) continue;
			var name:String = line.substr(0, split).trim();
			if(name.startsWith('MOD_')) name = name.substr(4);
			var value:String = line.substr(split + 1).trim();
			if(value.startsWith('"')) value = value.substring(1, value.indexOf('"', 1) > 0 ? value.indexOf('"', 1) : value.length);
			var isTemplate:Bool = value.toUpperCase() == value && (value.startsWith('YOU/') || value.startsWith('YOUR MOD')); // the author did not fill it in
			if(value.length > 0 && !isTemplate && !values.exists(name)) values.set(name, value);
		}
		return values;
	}

	// the picture from modpack.ini, or the icon of the first song: Codename mods rarely have a picture
	public static function getIcon(mod:String):String
	{
		if(!isCodename(mod)) return null;
		var icon:String = readIni(mod).get('ICON');
		if(icon != null)
		{
			var path:String = Paths.mods('$mod/images/' + Path.withoutExtension(icon) + '.png');
			if(FileSystem.exists(path)) return path;
		}
		for (song in getSongs(mod))
		{
			if(song.meta.icon == null) continue;
			for (path in ['images/icons/${song.meta.icon}.png', 'images/icons/${song.meta.icon}/icon.png', 'images/icons/icon-${song.meta.icon}.png'])
				if(FileSystem.exists(Paths.mods('$mod/$path'))) return Paths.mods('$mod/$path');
		}
		return null;
	}

	public static function currentMod():String
		return isCodename(Mods.currentModDirectory) ? Mods.currentModDirectory : null;

	public static function readFolder(path:String):Array<String>
	{
		#if sys
		if(FileSystem.exists(path) && FileSystem.isDirectory(path)) return FileSystem.readDirectory(path);
		#end
		return [];
	}

	// "Pocket Edition", "Pocket_Edition" and "pocket-edition" are the same song
	static function simplify(name:String):String
	{
		var result:StringBuf = new StringBuf();
		name = name.toLowerCase();
		for (i in 0...name.length)
		{
			var code:Int = name.charCodeAt(i);
			if((code >= 'a'.code && code <= 'z'.code) || (code >= '0'.code && code <= '9'.code) || code > 127) result.addChar(code);
		}
		return result.toString();
	}

	/**
	 * A file with a Psych path that has another place in Codename mods. Gives null if there is no such file.
	 */
	public static function getFile(mod:String, key:String):String
	{
		#if MODS_ALLOWED
		if(!isCodename(mod)) return null;
		var folder:String = Paths.mods(mod + '/');
		var path:String = null;

		if(key.startsWith('songs/'))
		{
			var parts:Array<String> = key.split('/');
			if(parts.length != 3) return null;
			var song:CodenameSongInfo = getSong(mod, parts[1]);
			if(song == null) return null;

			var file:String = parts[2];
			var voices = vocalFiles.get(mod + '/' + song.folder);
			if(file.startsWith('Voices-') && voices != null)
			{
				var ext:String = Path.extension(file);
				if(file.startsWith('Voices-Player.')) file = voices.player == '' ? null : 'Voices${voices.player}.$ext';
				else if(file.startsWith('Voices-Opponent.')) file = voices.opponent == '' ? null : 'Voices${voices.opponent}.$ext';
				if(file == null) return null;
			}
			path = '${folder}songs/${song.folder}/song/$file';
		}
		else if(key.startsWith('images/icons/') && key.endsWith('.png'))
			path = folder + key.substr(0, key.length - 4) + '/icon.png';
		else if(key.startsWith('images/game/notes/') && key.endsWith('.xml')) // the mod has only the picture, the rest is taken from the engine
		{
			if(isUsualNotes(folder + key.substr(0, key.length - 4) + '.png')) path = Paths.getSharedPath('images/codename/notes.xml');
		}
		else if(key.startsWith('images/storymenu/'))
		{
			var week:String = Path.withoutExtension(key.substr('images/storymenu/'.length));
			if(weekSprites.exists(week)) path = weekSprites.get(week);
		}
		return (path != null && FileSystem.exists(path)) ? path : null;
		#else
		return null;
		#end
	}

	// is there an arrow skin that can be used
	public static function hasNotes(mod:String, name:String):Bool
	{
		#if MODS_ALLOWED
		var file:String = Paths.mods('$mod/images/game/notes/$name');
		return FileSystem.exists('$file.png') && (FileSystem.exists('$file.xml') || isUsualNotes('$file.png'));
		#else
		return false;
		#end
	}

	// a repainted picture of the usual arrows: they have the same size and places
	static function isUsualNotes(picture:String):Bool
	{
		#if sys
		if(!FileSystem.exists(picture)) return false;
		var file = File.read(picture, true);
		file.bigEndian = true;
		var result:Bool = false;
		try
		{
			file.seek(16, SeekBegin); // the size is always here in png
			result = file.readInt32() == 1496 && file.readInt32() == 759;
		}
		catch(e:Dynamic) {}
		file.close();
		return result;
		#else
		return false;
		#end
	}

	static function readXml(path:String):Access
	{
		#if sys
		if(!FileSystem.exists(path)) return null;
		try
		{
			var root:Xml = Xml.parse(File.getContent(path)).firstElement();
			if(root != null) return new Access(root);
		}
		catch(e:Dynamic) EasyMods.showError('$path: $e');
		#end
		return null;
	}

	public static function getFloat(node:Access, name:String, def:Float = 0):Float
	{
		if(node == null || !node.x.exists(name)) return def;
		var value:Float = Std.parseFloat(node.x.get(name));
		return Math.isNaN(value) ? def : value;
	}

	public static function getBool(node:Access, name:String, def:Bool = false):Bool
		return (node != null && node.x.exists(name)) ? node.x.get(name).trim().toLowerCase() == 'true' : def;

	public static function getColor(value:Dynamic, def:Int = 0xFFFFFFFF):FlxColor
	{
		if(value == null) return def;
		if(Std.isOfType(value, Float)) return Std.int(value);
		var color:Null<FlxColor> = FlxColor.fromString(Std.string(value).trim());
		return color != null ? color : def;
	}

	// "0..5,8,10..12"
	public static function getIndices(value:String):Array<Int>
	{
		var list:Array<Int> = [];
		if(value == null) return list;
		for (part in value.split(','))
		{
			var ends:Array<String> = part.trim().split('..');
			var from:Null<Int> = Std.parseInt(ends[0]);
			if(from == null) continue;
			var to:Null<Int> = ends.length > 1 ? Std.parseInt(ends[1]) : from;
			if(to == null) to = from;
			if(from <= to) for (i in from...to + 1) list.push(i);
			else
			{
				var i:Int = from;
				while(i >= to) list.push(i--);
			}
		}
		return list;
	}

	// ---------------- SONGS ----------------
	public static function getSongs(mod:String):Array<CodenameSongInfo>
	{
		if(songs.exists(mod)) return songs.get(mod);

		var list:Array<CodenameSongInfo> = [];
		#if sys
		var root:String = Paths.mods('$mod/songs/');
		for (folder in readFolder(root))
		{
			var charts:Array<String> = [for (file in readFolder('$root$folder/charts')) if(file.toLowerCase().endsWith('.json')) Path.withoutExtension(file)];
			if(charts.length < 1) continue;

			var meta:Dynamic = {};
			if(FileSystem.exists('$root$folder/meta.json'))
			{
				try meta = Json.parse(File.getContent('$root$folder/meta.json'))
				catch(e:Dynamic) EasyMods.showError('$root$folder/meta.json: $e');
			}

			// only difficulties that really have a chart
			var difficulties:Array<String> = [];
			var wanted:Array<String> = meta.difficulties;
			if(wanted != null)
				for (diff in wanted)
					for (chart in charts)
						if(chart.toLowerCase() == diff.trim().toLowerCase() && !difficulties.contains(capitalize(chart))) difficulties.push(capitalize(chart));
			if(difficulties.length < 1)
			{
				for (diff in ['easy', 'normal', 'hard']) for (chart in charts) if(chart.toLowerCase() == diff) difficulties.push(capitalize(chart));
				for (chart in charts) if(!difficulties.contains(capitalize(chart))) difficulties.push(capitalize(chart));
			}

			var name:String = folder;
			if(meta.displayName != null && simplify(Std.string(meta.displayName)).length > 0) name = Std.string(meta.displayName).trim();
			list.push({folder: folder, name: name, meta: meta, difficulties: difficulties});
		}
		// two songs with the same shown name would open the same chart
		for (song in list)
			for (other in list)
				if(song != other && simplify(song.name) == simplify(other.name)) song.name = song.folder;
		#end
		songs.set(mod, list);
		return list;
	}

	static function capitalize(text:String):String
		return text.charAt(0).toUpperCase() + text.substr(1).toLowerCase();

	public static function getSong(mod:String, name:String):CodenameSongInfo
	{
		if(!isCodename(mod) || name == null) return null;
		var id:String = simplify(name);
		var list:Array<CodenameSongInfo> = getSongs(mod);
		for (song in list) if(simplify(song.folder) == id) return song;
		for (song in list) if(simplify(song.name) == id) return song;
		return null;
	}

	/**
	 * Loads a chart of the current mod as a Psych chart, gives null if the song is not from a Codename mod
	 * @param file "song-hard", the name Psych would look for
	 */
	public static function loadChart(file:String, name:String):SwagSong
	{
		#if sys
		var mod:String = currentMod();
		if(mod == null) return null;
		var song:CodenameSongInfo = getSong(mod, name);
		if(song == null) return null;

		var diff:String = Paths.formatToSongPath(file);
		var prefix:String = Paths.formatToSongPath(name);
		diff = diff.startsWith(prefix) ? diff.substr(prefix.length) : '';
		if(diff.startsWith('-')) diff = diff.substr(1);
		if(diff.length < 1) diff = Paths.formatToSongPath(Difficulty.getDefault());

		var folder:String = Paths.mods('$mod/songs/${song.folder}/');
		for (chart in readFolder(folder + 'charts'))
			if(chart.toLowerCase().endsWith('.json') && Paths.formatToSongPath(Path.withoutExtension(chart)) == diff)
				return convertChart(mod, song, Path.withoutExtension(chart), Json.parse(File.getContent(folder + 'charts/' + chart)));

		throw 'no chart for difficulty "$diff" in ${folder}charts/';
		#end
		return null;
	}

	static function convertChart(mod:String, song:CodenameSongInfo, difficulty:String, data:Dynamic):SwagSong
	{
		if(data.codenameChart != true && data.codenameChart != 'true') // Codename mods can have charts of old engines too
		{
			var old:SwagSong = Song.parseJSON(Json.stringify(data), song.folder);
			old.song = song.name;
			old.codename = {mod: mod, folder: song.folder, difficulty: difficulty, meta: song.meta, stage: old.stage, events: [], noteTypes: [], strumLines: [
				{type: 0, position: 'dad', characters: [old.player2], notes: []},
				{type: 1, position: 'boyfriend', characters: [old.player1], notes: []},
				{type: 2, position: 'girlfriend', characters: [old.gfVersion], notes: [], visible: false}
			]};
			vocalFiles.set(mod + '/' + song.folder, {player: '-Player', opponent: '-Opponent'});
			return old;
		}

		// the chart can overwrite the meta of the song
		var meta:Dynamic = Reflect.copy(song.meta);
		if(data.meta != null) for (field in Reflect.fields(data.meta)) if(Reflect.field(data.meta, field) != null) Reflect.setField(meta, field, Reflect.field(data.meta, field));
		meta.name = song.folder;
		if(meta.displayName == null) meta.displayName = song.name;
		var bpm:Float = meta.bpm != null ? meta.bpm : 100;
		var beats:Float = meta.beatsPerMeasure != null ? meta.beatsPerMeasure : 4;

		// events: from the chart and from events.json
		var events:Array<CodenameEvent> = [];
		var eventLists:Array<Array<Dynamic>> = [data.events];
		var eventsPath:String = Paths.mods('$mod/songs/${song.folder}/events.json');
		if(FileSystem.exists(eventsPath))
		{
			try eventLists.push(Json.parse(File.getContent(eventsPath)).events)
			catch(e:Dynamic) EasyMods.showError('$eventsPath: $e');
		}
		var oldNames:Map<Int, String> = [-1 => 'HScript Call', 1 => 'Camera Movement', 2 => 'BPM Change', 3 => 'Alt Animation Toggle'];
		for (list in eventLists)
		{
			if(list == null) continue;
			for (event in list)
			{
				var name:String = event.name != null ? event.name : oldNames.get(event.type);
				if(name != null && event.time != null) events.push({name: name, time: event.time, params: event.params != null ? event.params : []});
			}
		}
		haxe.ds.ArraySort.sort(events, function(a, b) return a.time < b.time ? -1 : (a.time > b.time ? 1 : 0)); // keeps the order of events with the same time

		// strumlines
		var lines:Array<Dynamic> = [for (line in (data.strumLines : Array<Dynamic>)) if(line != null) line];
		var player:Dynamic = null;
		var opponent:Dynamic = null;
		var girlfriend:Dynamic = null;
		for (line in lines)
		{
			if(line.type == null) line.type = 0;
			if(line.position == null) line.position = line.type == 1 ? 'boyfriend' : (line.type == 2 ? 'girlfriend' : 'dad');
			if(line.characters == null) line.characters = [];
			if(line.notes == null) line.notes = [];
			if(line.type == 1 && player == null) player = line;
			else if(line.type == 0 && opponent == null) opponent = line;
			else if(line.type == 2 && girlfriend == null) girlfriend = line;
		}
		function suffix(line:Dynamic):String return (line != null && line.vocalsSuffix != null) ? line.vocalsSuffix : '';
		vocalFiles.set(mod + '/' + song.folder, {player: suffix(player), opponent: suffix(opponent)});

		// notes
		var noteTypes:Array<String> = data.noteTypes != null ? data.noteTypes : [];
		var notes:Array<Array<Dynamic>> = [];
		for (line in lines)
			for (note in (line.notes : Array<Dynamic>))
			{
				if(note == null || note.id == null || note.id < 0 || note.id > 3) continue; // only 4 keys
				var type:String = (note.type != null && note.type > 0) ? noteTypes[Std.int(note.type) - 1] : null;
				switch(type)
				{
					case null, 'Default Note': type = line.type == 2 ? 'GF Sing' : '';
					case 'No Anim Note', 'No Animation Note': type = 'No Animation';
					case 'Alt Anim Note', 'Alt Animation Note': type = 'Alt Animation';
				}
				notes.push([note.time, line.type == 1 ? note.id : note.id + 4, note.sLen != null ? note.sLen : 0, type]);
			}
		notes.sort(function(a, b) return a[0] < b[0] ? -1 : (a[0] > b[0] ? 1 : 0));

		// sections: Psych keeps notes, tempo and the camera in them
		var changes:Array<CodenameEvent> = [for (event in events) if(event.name == 'BPM Change' || event.name == 'Continuous BPM Change' || event.name == 'Time Signature Change') event];
		var end:Float = notes.length > 0 ? notes[notes.length - 1][0] + notes[notes.length - 1][2] : 0;
		if(events.length > 0) end = Math.max(end, events[events.length - 1].time);
		var sections:Array<SwagSection> = [];
		var time:Float = 0;
		var curBPM:Float = bpm;
		var curNote:Int = 0;
		while(time <= end + 10000)
		{
			var stepTime:Float = 60000 / curBPM / 4;
			var section:SwagSection = {sectionNotes: [], sectionBeats: beats, mustHitSection: false};
			while(changes.length > 0 && changes[0].time <= time + stepTime / 2)
			{
				var change:CodenameEvent = changes.shift();
				var value:Float = Std.parseFloat(Std.string(change.params[0]));
				if(Math.isNaN(value) || value <= 0) continue;
				if(change.name == 'Time Signature Change') beats = section.sectionBeats = value;
				else
				{
					curBPM = value;
					stepTime = 60000 / curBPM / 4;
				}
			}
			section.bpm = curBPM;
			section.changeBPM = sections.length > 0 ? sections[sections.length - 1].bpm != curBPM : curBPM != bpm;

			var steps:Int = Std.int(Math.max(1, Math.round(section.sectionBeats * 4)));
			if(changes.length > 0 && changes[0].time < time + steps * stepTime) // the section ends where the tempo changes
			{
				steps = Std.int(Math.max(1, Math.round((changes[0].time - time) / stepTime)));
				section.sectionBeats = steps / 4;
			}
			time += steps * stepTime;
			while(curNote < notes.length && notes[curNote][0] < time) section.sectionNotes.push(notes[curNote++]);
			sections.push(section);
			if(sections.length > 20000) break;
		}

		var strumSkin:String = null;
		if(hasNotes(mod, 'default')) strumSkin = 'game/notes/default';

		var result:SwagSong = {
			song: song.name,
			notes: sections,
			events: [], // CodenameSong runs them
			bpm: bpm,
			needsVoices: meta.needsVoices != false,
			speed: data.scrollSpeed != null ? data.scrollSpeed : 2,
			offset: 0,
			player1: getName(player, 'bf'),
			player2: getName(opponent, 'dad'),
			gfVersion: getName(girlfriend, 'gf'),
			stage: data.stage != null && data.stage != '' ? data.stage : 'stage',
			format: 'psych_v1_convert'
		};
		if(strumSkin != null)
		{
			result.arrowSkin = strumSkin;
			result.disableNoteRGB = true;
		}
		var xml:Access = readXml(getDataPath(mod, 'characters/${result.player1}.xml'));
		if(xml != null && xml.x.exists('gameOverChar') && FileSystem.exists(getDataPath(mod, 'characters/${xml.x.get("gameOverChar")}.xml')))
			result.gameOverChar = xml.x.get('gameOverChar');

		result.codename = {mod: mod, folder: song.folder, difficulty: difficulty, meta: meta, stage: result.stage, events: events, noteTypes: noteTypes, strumLines: lines, scrollSpeed: result.speed};
		return result;
	}

	static function getName(line:Dynamic, def:String):String
	{
		var name:String = line != null ? line.characters[0] : null;
		return (name != null && name.length > 0) ? name : def;
	}

	public static function getDataPath(mod:String, file:String):String
		return Paths.mods('$mod/data/$file');

	// ---------------- WEEKS ----------------
	public static function addWeeks(mod:String)
	{
		#if sys
		var weeks:Array<Access> = [];
		var names:Array<String> = [];
		for (line in CoolUtil.coolTextFile(getDataPath(mod, 'weeks/weeks.txt'))) if(line.length > 0 && !line.startsWith('#')) names.push(line);
		for (file in readFolder(getDataPath(mod, 'weeks/weeks'))) if(file.toLowerCase().endsWith('.xml') && !names.contains(Path.withoutExtension(file))) names.push(Path.withoutExtension(file));

		var order:Array<CodenameSongInfo> = [];
		function addSong(name:String)
		{
			var song:CodenameSongInfo = getSong(mod, name);
			if(song != null && !order.contains(song)) order.push(song);
		}

		for (name in names)
		{
			var xml:Access = readXml(getDataPath(mod, 'weeks/weeks/$name.xml'));
			if(xml == null) continue;

			var list:Array<CodenameSongInfo> = [];
			for (node in xml.nodes.song)
			{
				var song:CodenameSongInfo = getSong(mod, StringTools.trim(node.innerData));
				if(song == null) continue;
				list.push(song);
				addSong(song.folder);
			}
			if(!PlayState.isStoryMode || list.length < 1) continue;

			// a week can only have the difficulties that all of its songs have
			var diffs:Array<String> = [for (diff in list[0].difficulties) if(Lambda.foreach(list, function(song) return song.difficulties.contains(diff))) diff];
			if(diffs.length < 1) continue;

			var id:String = 'codename_${simplify(mod)}_$name';
			var sprite:String = xml.x.exists('sprite') ? xml.x.get('sprite') : name;
			weekSprites.set(id, Paths.mods('$mod/images/menus/storymenu/weeks/$sprite.png'));
			pushWeek(mod, id, xml.x.exists('name') ? xml.x.get('name') : name, list, diffs);
		}
		if(PlayState.isStoryMode) return;

		for (file in ['config/freeplaySonglist.txt', 'freeplaySonglist.txt'])
			for (line in CoolUtil.coolTextFile(getDataPath(mod, file))) if(line.length > 0) addSong(line);
		for (song in getSongs(mod)) addSong(song.folder);
		for (song in order) pushWeek(mod, 'codename_${simplify(mod)}_song_${simplify(song.folder)}', song.name, [song], song.difficulties); // every song can have its own difficulties
		#end
	}

	static function pushWeek(mod:String, id:String, name:String, list:Array<CodenameSongInfo>, difficulties:Array<String>)
	{
		if(WeekData.weeksLoaded.exists(id)) return;
		var week:WeekData = new WeekData({
			songs: [for (song in list)
			{
				var color:FlxColor = getColor(song.meta.color, 0xFF9271FD);
				([song.name, song.meta.icon != null ? song.meta.icon : 'face', [color.red, color.green, color.blue]] : Array<Dynamic>);
			}],
			weekCharacters: ['', '', ''],
			weekBackground: '',
			weekBefore: '',
			storyName: name,
			weekName: name,
			startUnlocked: true,
			hiddenUntilUnlocked: false,
			hideStoryMode: false,
			hideFreeplay: false,
			difficulties: difficulties.join(',')
		}, id);
		week.folder = mod;
		WeekData.weeksLoaded.set(id, week);
		WeekData.weeksList.push(id);
	}

	// ---------------- CHARACTERS ----------------
	// images of the base characters have other names in Psych
	static final baseImages:Map<String, String> = [
		'bf' => 'BOYFRIEND', 'dad' => 'DADDY_DEAREST', 'gf' => 'GF_assets', 'bf-dead' => 'BOYFRIEND_DEAD', 'spooky' => 'spooky_kids_assets', 'pico' => 'Pico_FNF_assetss',
		'monster' => 'Monster_Assets', 'mom' => 'Mom_Assets'
	];

	/**
	 * A character of the current Codename mod in the Psych format, null if the mod has no such character
	 */
	public static function getCharacter(name:String, isPlayer:Bool):Dynamic
	{
		var mod:String = currentMod();
		if(mod == null) return null;
		var xml:Access = readXml(getDataPath(mod, 'characters/$name.xml'));
		if(xml == null) return null;

		var folder:String = Paths.mods('$mod/images/');
		var sprite:String = xml.x.exists('sprite') ? xml.x.get('sprite') : name;
		var images:Array<String> = ['characters/$sprite'];
		if(!FileSystem.exists('${folder}characters/$sprite.png') && baseImages.exists(sprite)) images = ['characters/' + baseImages.get(sprite)];
		for (node in xml.elements)
		{
			if(node.name != 'spritesheet' && node.name != 'sheet') continue;
			var path:String = node.x.exists('path') ? node.x.get('path') : (node.x.firstChild() != null ? node.x.firstChild().nodeValue : null);
			if(path == null) continue;
			path = StringTools.trim(path);
			if(!images.contains(path) && FileSystem.exists('$folder$path.png')) images.push(path);
		}
		if(images.length > 1 && !FileSystem.exists('$folder${images[0]}.png')) images.shift(); // only <spritesheet> nodes

		var scale:Float = getFloat(xml, 'scale', 1);
		// drawn for the other side: Codename swaps left and right and mirrors the offsets
		var mirrored:Bool = (isPlayer != getBool(xml, 'isPlayer'));

		var animations:Array<Dynamic> = [];
		for (node in xml.nodes.anim)
		{
			if(!node.x.exists('name') || !node.x.exists('anim')) continue;
			var anim:String = node.x.get('name');
			if(mirrored)
			{
				if(anim.startsWith('singLEFT')) anim = 'singRIGHT' + anim.substr('singLEFT'.length);
				else if(anim.startsWith('singRIGHT')) anim = 'singLEFT' + anim.substr('singRIGHT'.length);
			}
			animations.push({
				anim: anim,
				name: node.x.get('anim'),
				fps: Math.round(getFloat(node, 'fps', getFloat(xml, 'defFps', 24))),
				loop: getBool(node, 'loop'),
				indices: getIndices(node.x.get('indices')),
				offsets: [Math.round(getFloat(node, 'x') * scale), Math.round(getFloat(node, 'y') * scale)]
			});
		}

		var color:FlxColor = getColor(xml.x.get('color'), isPlayer ? 0xFF66FF33 : 0xFFFF0000);
		var x:Float = getFloat(xml, 'x');
		return {
			animations: animations,
			image: images.join(','),
			scale: scale,
			sing_duration: getFloat(xml, 'holdTime', 4),
			healthicon: xml.x.exists('icon') ? xml.x.get('icon') : name,
			position: [mirrored ? -x : x, getFloat(xml, 'y')],
			camera_position: [0, 0], // CodenameSong finds the camera position itself
			flip_x: getBool(xml, 'flipX'),
			no_antialiasing: !getBool(xml, 'antialiasing', true),
			healthbar_colors: [color.red, color.green, color.blue],
			vocals_file: '',
			_codename: {x: x, y: getFloat(xml, 'y'), camx: getFloat(xml, 'camx'), camy: getFloat(xml, 'camy'), mirrored: mirrored}
		};
	}

	// the parts that need the loaded images
	public static function finishCharacter(char:Character, json:Dynamic)
	{
		var info:Dynamic = json._codename;
		info.width = char.frameWidth;
		info.height = char.frameHeight;
		char.extraData.set('codename', info);
		if(info.mirrored != true || char.isAnimateAtlas || char.frames == null) return;

		var baseWidth:Float = char.frames.frames.length > 0 ? char.frames.frames[0].sourceSize.x : char.frameWidth;
		for (anim in char.animationsArray)
		{
			var loaded = char.animation.getByName(anim.anim);
			if(loaded == null || loaded.numFrames < 1) continue;
			var frame = char.frames.frames[loaded.frames[0]];
			if(frame == null) continue;
			char.addOffset(anim.anim, char.jsonScale * (frame.sourceSize.x - baseWidth) - anim.offsets[0], anim.offsets[1]);
		}
	}

	// ---------------- STAGES ----------------
	public static function getStageXml(name:String):Access
	{
		var mod:String = currentMod();
		return mod != null ? readXml(getDataPath(mod, 'stages/$name.xml')) : null;
	}

	/**
	 * A stage of the current Codename mod: only the positions, the sprites are made by CodenameStage
	 */
	public static function getStage(name:String):StageFile
	{
		var xml:Access = getStageXml(name);
		if(xml == null) return null;

		var stage:CodenameStage = new CodenameStage(name, xml);
		var file:StageFile = StageData.dummy();
		file.defaultZoom = stage.defaultZoom;
		var bf = stage.characterPoses.get('boyfriend'), gf = stage.characterPoses.get('girlfriend'), dad = stage.characterPoses.get('dad');
		file.boyfriend = [bf.x, bf.y];
		file.girlfriend = [gf.x, gf.y];
		file.opponent = [dad.x, dad.y];
		file.preload = {};
		for (image in stage.getImages()) Reflect.setField(file.preload, 'images/$image', -1);
		return file;
	}
}

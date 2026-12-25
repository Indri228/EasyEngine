package backend;

import flixel.util.FlxSave;

typedef ModStats = {
	var time:Float; // seconds
	var songs:Int; // songs played to the end
}

typedef SongStats = {
	var name:String;
	var mod:String;
	var time:Float;
	var plays:Int;
	var best:Float; // 0...1
}

/** Easy Engine: how much the player played. Only the time in songs is counted, pauses are not. */
class GameStats
{
	static var save:FlxSave;

	public static var time(default, null):Float = 0;
	public static var songs(default, null):Int = 0;
	public static var notes(default, null):Int = 0;
	public static var misses(default, null):Int = 0;
	public static var mods(default, null):Map<String, ModStats> = [];
	public static var list(default, null):Map<String, SongStats> = [];

	static function load()
	{
		if(save != null) return;
		save = new FlxSave();
		save.bind('stats', CoolUtil.getSavePath());
		if(save.data.time != null) time = save.data.time;
		if(save.data.songs != null) songs = save.data.songs;
		if(save.data.notes != null) notes = save.data.notes;
		if(save.data.misses != null) misses = save.data.misses;
		if(save.data.mods != null) mods = save.data.mods;
		if(save.data.list != null) list = save.data.list;
	}

	public static function flush()
	{
		load();
		save.data.time = time;
		save.data.songs = songs;
		save.data.notes = notes;
		save.data.misses = misses;
		save.data.mods = mods;
		save.data.list = list;
		save.flush();
	}

	// '' is the game itself
	static function key(mod:String):String
		return mod == null ? '' : mod;

	static function getSong(mod:String, name:String):SongStats
	{
		var id:String = key(mod) + '/' + Paths.formatToSongPath(name);
		var song:SongStats = list.get(id);
		if(song == null)
		{
			song = {name: name, mod: key(mod), time: 0, plays: 0, best: 0};
			list.set(id, song);
		}
		return song;
	}

	public static function getMod(mod:String):ModStats
	{
		load();
		var stats:ModStats = mods.get(key(mod));
		return stats != null ? stats : {time: 0, songs: 0};
	}

	static function touchMod(mod:String):ModStats
	{
		var stats:ModStats = getMod(mod);
		mods.set(key(mod), stats);
		return stats;
	}

	public static function addTime(mod:String, name:String, seconds:Float)
	{
		if(seconds <= 0) return;
		load();
		time += seconds;
		touchMod(mod).time += seconds;
		getSong(mod, name).time += seconds;
	}

	public static function addSong(mod:String, name:String, accuracy:Float, hits:Int, missed:Int)
	{
		load();
		songs++;
		notes += hits;
		misses += missed;
		touchMod(mod).songs++;
		var song:SongStats = getSong(mod, name);
		song.plays++;
		song.best = Math.max(song.best, FlxMath.bound(accuracy, 0, 1));
		flush();
	}

	public static function getFavorite():SongStats
	{
		load();
		var result:SongStats = null;
		for (song in list) if(result == null || song.time > result.time) result = song;
		return result;
	}

	public static function getBest():SongStats
	{
		load();
		var result:SongStats = null;
		for (song in list) if(song.plays > 0 && (result == null || song.best > result.best)) result = song;
		return result;
	}

	/** Folders of the mods, the most played one is first */
	public static function getTopMods():Array<String>
	{
		load();
		var result:Array<String> = [for (mod => stats in mods) if(stats.time > 0) mod];
		result.sort(function(a, b) return mods.get(a).time > mods.get(b).time ? -1 : 1);
		return result;
	}

	public static function modName(folder:String):String
	{
		if(folder.length < 1) return Language.getPhrase('stats_base_game', 'Without mods');
		var pack:Dynamic = Mods.getPack(folder);
		return (pack != null && pack.name != null) ? Std.string(pack.name) : folder;
	}

	/** "2 h 15 min" */
	public static function formatTime(seconds:Float):String
	{
		var minutes:Int = Std.int(seconds / 60);
		if(seconds <= 0) return Language.getPhrase('time_none', 'not played yet');
		if(minutes < 1) return Language.getPhrase('time_moment', 'less than a minute');
		if(minutes < 60) return Language.getPhrase('time_minutes', '{1} min', [minutes]);
		return Language.getPhrase('time_hours', '{1} h {2} min', [Std.int(minutes / 60), minutes % 60]);
	}
}

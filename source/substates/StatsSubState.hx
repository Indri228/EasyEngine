package substates;

import backend.GameStats;

/** Easy Engine: statistics of the player, opened with TAB in the achievements */
class StatsSubState extends MusicBeatSubstate
{
	static inline var MODS_SHOWN:Int = 6;

	var time:Float = 0;
	var bars:Array<{sprite:FlxSprite, width:Float}> = [];

	override function create()
	{
		super.create();
		cameras = [FlxG.cameras.list[FlxG.cameras.list.length - 1]];

		addBox(0, 0, FlxG.width, FlxG.height, 0xFF08120C, 0.9);
		var title:FlxText = addText(0, 30, Language.getPhrase('stats_title', 'STATISTICS'), 46, 0xFF3DDC6B, FlxG.width);
		title.alignment = CENTER;

		// numbers
		var played:Int = GameStats.notes + GameStats.misses;
		var best:SongStats = GameStats.getBest();
		addCard(40, 110, Language.getPhrase('stats_time', 'Time in songs'), GameStats.formatTime(GameStats.time));
		addCard(350, 110, Language.getPhrase('stats_songs', 'Songs finished'), Std.string(GameStats.songs));
		addCard(40, 250, Language.getPhrase('stats_notes', 'Notes hit'), Std.string(GameStats.notes));
		addCard(350, 250, Language.getPhrase('stats_misses', 'Misses'), Std.string(GameStats.misses));
		addWide(390, Language.getPhrase('stats_best', 'Best accuracy'), best == null ? '-' : CoolUtil.floorDecimal(best.best * 100, 2) + '%  ' + best.name);
		var favorite:SongStats = GameStats.getFavorite();
		addWide(520, Language.getPhrase('stats_favorite', 'Favorite song'), favorite == null ? '-' : favorite.name + '  (' + GameStats.formatTime(favorite.time) + ')');

		// mods
		addBox(670, 110, 570, 530, 0xFF163524, 0.95);
		addText(695, 128, Language.getPhrase('stats_mods', 'Time in mods'), 26, 0xFFC6FF4A);
		var folders:Array<String> = GameStats.getTopMods();
		if(folders.length < 1) addText(695, 190, Language.getPhrase('stats_empty', 'Play a song first'), 24, 0xFF9BC9AA);
		for (i in 0...Std.int(Math.min(folders.length, MODS_SHOWN)))
		{
			var stats:ModStats = GameStats.getMod(folders[i]);
			var y:Float = 178 + i * 75;
			addText(695, y, GameStats.modName(folders[i]), 22, 0xFFF2FFF5, 300);
			var label:FlxText = addText(1000, y, GameStats.formatTime(stats.time), 20, 0xFF9BC9AA, 215);
			label.alignment = RIGHT;
			addBox(695, y + 34, 520, 16, 0xFF0E1F16, 1);
			var bar:FlxSprite = addBox(695, y + 34, 1, 16, 0xFF3DDC6B, 1);
			bar.origin.set(0, 0);
			bar.offset.set(0, 0);
			bars.push({sprite: bar, width: Math.max(4, 520 * stats.time / GameStats.getMod(folders[0]).time)});
		}

		var hint:FlxText = addText(0, FlxG.height - 46, Language.getPhrase('stats_hint', 'ESC - Back'), 20, 0xFFF2FFF5, FlxG.width);
		hint.alignment = CENTER;
	}

	function addCard(x:Float, y:Float, name:String, value:String)
	{
		addBox(x, y, 290, 120, 0xFF163524, 0.95);
		addBox(x, y, 6, 120, 0xFF3DDC6B, 1);
		addText(x + 24, y + 18, name, 20, 0xFF9BC9AA, 250);
		addText(x + 24, y + 56, value, 34, 0xFFF2FFF5, 250);
	}

	function addWide(y:Float, name:String, value:String)
	{
		addBox(40, y, 600, 120, 0xFF163524, 0.95);
		addBox(40, y, 6, 120, 0xFFC6FF4A, 1);
		addText(64, y + 18, name, 20, 0xFF9BC9AA, 560);
		addText(64, y + 56, value, 30, 0xFFF2FFF5, 560);
	}

	function addBox(x:Float, y:Float, width:Float, height:Float, color:FlxColor, alpha:Float):FlxSprite
	{
		var box:FlxSprite = new FlxSprite(x, y).makeGraphic(1, 1, color);
		box.scale.set(width, height);
		box.updateHitbox();
		box.scrollFactor.set();
		box.alpha = alpha;
		add(box);
		return box;
	}

	// one line; what does not fit becomes smaller
	function addText(x:Float, y:Float, text:String, size:Int, color:FlxColor, maxWidth:Float = 0):FlxText
	{
		var label:FlxText = ModSwitchSubState.makeText(x, y, 0, text, size);
		label.color = color;
		if(maxWidth > 0)
		{
			while(label.width > maxWidth && label.size > 12) label.size--;
			label.fieldWidth = maxWidth;
		}
		add(label);
		return label;
	}

	var opened:Bool = false;
	override function update(elapsed:Float)
	{
		super.update(elapsed);
		time += elapsed;
		var progress:Float = FlxEase.quadOut(Math.min(1, time / 0.6));
		for (bar in bars) bar.sprite.scale.x = Math.max(1, bar.width * progress);

		if(!opened) // the TAB that opened it must not close it
		{
			opened = true;
			return;
		}
		if(controls.BACK || controls.ACCEPT || FlxG.keys.justPressed.TAB)
		{
			FlxG.sound.play(Paths.sound('cancelMenu'));
			close();
		}
	}
}

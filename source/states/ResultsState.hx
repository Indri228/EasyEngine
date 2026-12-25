package states;

import objects.HealthIcon;

/** Numbers of one song, or of a whole week */
class SongResult
{
	public var title:String = '';
	public var difficulty:String = '';
	public var score:Int = 0;
	public var misses:Int = 0;
	public var maxCombo:Int = 0;
	public var hits:Array<Int> = [0, 0, 0, 0]; // sick, good, bad, shit
	public var notesHit:Float = 0;
	public var notesPlayed:Int = 0;
	public var oldScore:Int = 0;
	public var icon:String = 'bf';
	public var folder:String = '';

	public function new() {}

	/** 0...1 */
	public function getAccuracy():Float
		return notesPlayed > 0 ? FlxMath.bound(notesHit / notesPlayed, 0, 1) : 0;

	public function addSong(game:PlayState)
	{
		score += game.songScore;
		misses += game.songMisses;
		maxCombo = Std.int(Math.max(maxCombo, game.maxCombo));
		for (i in 0...hits.length)
			if(game.ratingsData[i] != null) hits[i] += game.ratingsData[i].hits;
		notesHit += game.totalNotesHit;
		// botplay does not count played notes
		notesPlayed += game.totalPlayed > 0 ? game.totalPlayed : Lambda.fold(game.ratingsData, function(rating, sum) return sum + rating.hits, 0);
		difficulty = Difficulty.getString();
		if(game.boyfriend != null) icon = game.boyfriend.healthIcon;
		folder = Mods.currentModDirectory;
	}
}

/**
 * Easy Engine: what the player got in the song, opened after the end of it.
 * A mod can turn it off with "resultsScreen": false in data/easy.json,
 * it is also skipped when the mod has its own script with "result" in the name.
 */
class ResultsState extends MusicBeatState
{
	public static var week:SongResult = new SongResult(); // all songs of the current week together

	static final ratingNames:Array<String> = ['SICK', 'GOOD', 'BAD', 'SHIT'];
	static final ratingColors:Array<FlxColor> = [0xFFC6FF4A, 0xFF3DDC6B, 0xFFFFC24A, 0xFFFF7A4A];

	var result:SongResult;
	var isWeek:Bool;

	var time:Float = 0;
	var leaving:Bool = false;
	var bars:Array<FlxSprite> = [];
	var numbers:Array<FlxText> = [];
	var values:Array<Int> = [];
	var scoreText:FlxText;
	var accuracyText:FlxText;
	var recordText:FlxText;
	var hint:FlxText;
	var grade:Alphabet;
	var icon:HealthIcon;
	var iconScale:Float = 1.35;

	static inline var BAR_WIDTH:Int = 300;
	static inline var COUNT_TIME:Float = 1.3; // the numbers grow for this long, then the grade appears

	public static function isNeeded(game:PlayState):Bool
	{
		if(!ClientPrefs.data.resultsScreen || EasyMods.hideResults) return false;
		if(game.cpuControlled && !EasyMods.hasArg('-results')) return false;

		var scripts:Array<String> = [];
		#if LUA_ALLOWED for (script in game.luaArray) if(script != null) scripts.push(script.scriptName); #end
		#if HSCRIPT_ALLOWED for (script in game.hscriptArray) if(script != null) scripts.push(script.origin); #end
		for (name in scripts)
			if(name != null && name.replace('\\', '/').split('/').pop().toLowerCase().contains('result')) return false;
		return true;
	}

	public function new(result:SongResult, isWeek:Bool = false)
	{
		super();
		this.result = result;
		this.isWeek = isWeek;
	}

	public static function getGrade(accuracy:Float):String
	{
		if(accuracy >= 1) return 'S+';
		if(accuracy >= 0.95) return 'S';
		if(accuracy >= 0.9) return 'A';
		if(accuracy >= 0.8) return 'B';
		if(accuracy >= 0.7) return 'C';
		if(accuracy >= 0.6) return 'D';
		return 'F';
	}

	static function getGradeColor(name:String):FlxColor
	{
		return switch(name)
		{
			case 'S+', 'S': 0xFFC6FF4A;
			case 'A': 0xFF3DDC6B;
			case 'B': 0xFF58D9C0;
			case 'C': 0xFFFFD84A;
			case 'D': 0xFFFFA04A;
			default: 0xFFFF6464;
		}
	}

	override function create()
	{
		#if DISCORD_ALLOWED
		DiscordClient.changePresence('Results', result.title);
		#end
		persistentUpdate = true;

		var bg:FlxSprite = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.antialiasing = ClientPrefs.data.antialiasing;
		bg.color = 0xFF1C5A35;
		bg.setGraphicSize(FlxG.width, FlxG.height);
		bg.updateHitbox();
		add(bg);

		addBox(50, 150, 690, 470, 0xFF0E1F16, 0.85);
		addBox(770, 150, 460, 470, 0xFF0E1F16, 0.85);
		addBox(0, 0, FlxG.width, 120, 0xFF0E1F16, 0.9);
		addBox(0, 120, FlxG.width, 5, 0xFF3DDC6B, 1);

		addText(164, 18, Language.getPhrase('results_title', 'RESULTS'), 50, 0xFF3DDC6B);
		addText(166, 76, result.title + ' - ' + result.difficulty, 26, 0xFFF2FFF5, 1060);

		// how well the notes were hit
		var most:Int = Std.int(Math.max(1, result.misses));
		for (count in result.hits) most = Std.int(Math.max(most, count));
		values = result.hits.concat([result.misses]);
		for (i in 0...values.length)
		{
			var isMiss:Bool = i >= ratingNames.length;
			var color:FlxColor = isMiss ? 0xFFFF6464 : ratingColors[i];
			var y:Float = 176 + i * 58;
			addText(80, y, isMiss ? Language.getPhrase('results_misses', 'MISSES') : ratingNames[i], 32, color);
			addBox(260, y + 4, BAR_WIDTH, 26, 0xFF163524, 1);

			var bar:FlxSprite = addBox(260, y + 4, 1, 26, color, 1);
			bar.origin.set(0, 0);
			bar.offset.set(0, 0);
			bar.scale.x = 0.001;
			bar.ID = Std.int(BAR_WIDTH * values[i] / most);
			bars.push(bar);
			numbers.push(addText(585, y, '0', 32, 0xFFF2FFF5));
		}
		addBox(80, 474, 630, 3, 0xFF2F8A52, 1);
		addText(80, 492, Language.getPhrase('results_combo', 'Best combo: {1}', [result.maxCombo]), 28, 0xFFF2FFF5);
		scoreText = addText(80, 530, '', 28, 0xFFF2FFF5);
		accuracyText = addText(80, 568, '', 28, 0xFFF2FFF5);

		// grade
		var name:String = getGrade(result.getAccuracy());
		grade = new Alphabet(0, 0, name, true);
		grade.setScale(3.4);
		grade.scrollFactor.set();
		grade.color = getGradeColor(name);
		grade.x = 1000 - grade.width / 2;
		grade.y = 305 - grade.height / 2;
		grade.visible = false;
		add(grade);

		Mods.currentModDirectory = result.folder;
		icon = new HealthIcon(result.icon);
		icon.scrollFactor.set();
		icon.scale.set(iconScale, iconScale); // grows from its middle
		icon.setPosition(1000 - icon.frameWidth / 2, 510 - icon.frameHeight / 2);
		if(name == 'F' && icon.animation.curAnim != null && icon.animation.curAnim.numFrames > 1) icon.animation.curAnim.curFrame = 1;
		add(icon);
		if(isWeek) Mods.loadTopMod();

		recordText = addText(770, 160, Language.getPhrase('results_record', 'NEW RECORD!'), 32, 0xFFC6FF4A, 460);
		recordText.alignment = CENTER;
		recordText.visible = false;

		addBox(0, FlxG.height - 60, FlxG.width, 60, 0xFF0E1F16, 0.9);
		hint = addText(0, FlxG.height - 44, Language.getPhrase(isWeek ? 'results_hint_week' : 'results_hint', isWeek ? 'ENTER - Continue' : 'ENTER - Continue     R - Play again'), 24, 0xFFF2FFF5, FlxG.width);
		hint.alignment = CENTER;

		showNumbers(0);
		super.create();
	}

	function addBox(x:Float, y:Float, width:Int, height:Int, color:FlxColor, alpha:Float):FlxSprite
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
		var label:FlxText = new FlxText(x, y, 0, text, size);
		label.setFormat(Paths.font('vcr.ttf'), size, color, LEFT, FlxTextBorderStyle.OUTLINE, 0xFF08120C);
		label.borderSize = 2;
		label.scrollFactor.set();
		label.antialiasing = ClientPrefs.data.antialiasing;
		if(maxWidth > 0)
		{
			while(label.width > maxWidth && label.size > 12) label.size--;
			label.fieldWidth = maxWidth;
		}
		add(label);
		return label;
	}

	function showNumbers(progress:Float)
	{
		for (i => bar in bars)
		{
			bar.scale.x = Math.max(0.001, bar.ID * progress);
			numbers[i].text = Std.string(Math.round(values[i] * progress));
		}
		scoreText.text = Language.getPhrase('results_score', 'Score: {1}', [Math.round(result.score * progress)]);
		accuracyText.text = Language.getPhrase('results_accuracy', 'Accuracy: {1}%', [CoolUtil.floorDecimal(result.getAccuracy() * 100 * progress, 2)]);
	}

	var lastTick:Int = 0;
	function showGrade()
	{
		grade.visible = true;
		FlxG.sound.play(Paths.sound('confirmMenu'), 0.6);
		if(ClientPrefs.data.flashing) FlxG.camera.flash(0x55F2FFF5, 0.4);
		if(result.score > result.oldScore && result.score > 0) recordText.visible = true;
		icon.scale.set(iconScale * 1.25, iconScale * 1.25);
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if(FlxG.sound.music != null) Conductor.songPosition = FlxG.sound.music.time;
		time += elapsed;

		var progress:Float = FlxMath.bound((time - 0.4) / COUNT_TIME, 0, 1);
		if(!grade.visible)
		{
			showNumbers(FlxEase.quadOut(progress));
			if(Std.int(progress * 14) != lastTick)
			{
				lastTick = Std.int(progress * 14);
				FlxG.sound.play(Paths.sound('scrollMenu'), 0.25);
			}
			if(progress >= 1) showGrade();
		}
		var mult:Float = FlxMath.lerp(iconScale, icon.scale.x, Math.exp(-elapsed * 9));
		icon.scale.set(mult, mult);
		recordText.alpha = 0.75 + 0.25 * Math.sin(time * 5);

		if(leaving) return;
		if(!isWeek && (FlxG.keys.justPressed.R || controls.RESET))
		{
			leaving = true;
			playAgain();
		}
		else if(controls.ACCEPT || controls.BACK || FlxG.mouse.justPressed || (EasyMods.hasArg('-results') && time > 8))
		{
			if(!grade.visible) // the first press only skips the counting
			{
				time = 0.4 + COUNT_TIME;
				return;
			}
			leaving = true;
			FlxG.sound.play(Paths.sound('cancelMenu'), 0.7);
			Mods.loadTopMod();
			if(isWeek) MusicBeatState.switchState(new StoryMenuState());
			else MusicBeatState.switchState(new FreeplayState());
		}
	}

	function playAgain()
	{
		FlxG.sound.play(Paths.sound('confirmMenu'), 0.7);
		Mods.currentModDirectory = result.folder;
		LoadingState.prepareToSong();
		LoadingState.loadAndSwitchState(new PlayState());
		#if !SHOW_LOADING_SCREEN FlxG.sound.music.stop(); #end
		#if (MODS_ALLOWED && DISCORD_ALLOWED)
		DiscordClient.loadModRPC();
		#end
	}

	override function beatHit()
	{
		super.beatHit();
		if(grade != null && grade.visible && !leaving) icon.scale.set(iconScale * 1.1, iconScale * 1.1);
	}
}

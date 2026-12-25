package substates;

import flixel.util.FlxStringUtil;

typedef PracticeLoop = {
	var song:String;
	var start:Float; // milliseconds
	var end:Float;
	var rate:Float;
	var loops:Int;
	var lastMisses:Int; // of the last repeat, -1 before it
}

/**
 * Easy Engine: choice of the part of the song that is repeated again and again.
 * The part is started by PlayState.practice, see PlayState.
 */
class PracticeSubState extends MusicBeatSubstate
{
	static inline var LINE_X:Int = 140;
	static inline var LINE_Y:Int = 190;
	static inline var LINE_WIDTH:Int = 1000;
	static inline var LINE_HEIGHT:Int = 90;
	static inline var MIN_LENGTH:Float = 2000;
	static inline var PARTS:Int = 125;

	// what was chosen last time in this song
	static var lastSong:String = null;
	static var start:Float = 0;
	static var end:Float = 15000;
	static var rate:Float = 1;

	var songEnd:Float;
	var curSelected:Int = 0;
	var holdTime:Float = 0;
	var selection:FlxSprite;
	var names:Array<FlxText> = [];
	var values:Array<FlxText> = [];

	override function create()
	{
		super.create();
		cameras = [FlxG.cameras.list[FlxG.cameras.list.length - 1]];

		var game:PlayState = PlayState.instance;
		songEnd = Math.max(MIN_LENGTH + 500, game.inst.length - 400); // the song must not end before the part
		var now:Float = Math.max(0, Math.floor(Conductor.songPosition / 1000) * 1000);
		if(PlayState.practice != null)
		{
			start = PlayState.practice.start;
			end = PlayState.practice.end;
			rate = PlayState.practice.rate;
		}
		else if(lastSong != PlayState.getPracticeName())
		{
			start = now;
			end = now + 15000;
			rate = 1;
		}
		lastSong = PlayState.getPracticeName();
		start = FlxMath.bound(start, 0, songEnd - MIN_LENGTH);
		end = FlxMath.bound(end, start + MIN_LENGTH, songEnd);

		addBox(0, 0, FlxG.width, FlxG.height, 0xFF08120C, 0.88);
		var title:FlxText = ModSwitchSubState.makeText(0, 50, FlxG.width, Language.getPhrase('practice_title', 'PRACTICE A PART'), 46);
		title.alignment = CENTER;
		title.color = 0xFF3DDC6B;
		add(title);
		var info:FlxText = ModSwitchSubState.makeText(0, 112, FlxG.width, Language.getPhrase('practice_info', 'The part repeats until you stop it. You cannot die, the score is not saved.'), 20);
		info.alignment = CENTER;
		info.color = 0xFF9BC9AA;
		add(info);

		// the line of the song: the more arrows, the higher the bar
		addBox(LINE_X, LINE_Y, LINE_WIDTH, LINE_HEIGHT, 0xFF163524, 1);
		selection = addBox(LINE_X, LINE_Y, 1, LINE_HEIGHT, 0xFF2F8A52, 1);
		selection.origin.set(0, 0);
		selection.offset.set(0, 0);
		var counts:Array<Int> = [for (i in 0...PARTS) 0];
		var most:Int = 1;
		for (section in PlayState.SONG.notes)
		{
			if(section == null || section.sectionNotes == null) continue;
			for (note in section.sectionNotes)
			{
				var data:Int = Std.int(note[1]);
				if(data < 0 || data > 3) continue; // only the arrows of the player
				var part:Int = Std.int(note[0] / game.inst.length * PARTS);
				if(part < 0 || part >= PARTS) continue;
				counts[part]++;
				if(counts[part] > most) most = counts[part];
			}
		}
		for (i => count in counts)
		{
			if(count < 1) continue;
			var height:Float = Math.max(4, (LINE_HEIGHT - 12) * count / most);
			addBox(LINE_X + i * LINE_WIDTH / PARTS + 1, LINE_Y + LINE_HEIGHT - height, LINE_WIDTH / PARTS - 2, height, 0xFFC6FF4A, 0.9);
		}
		addBox(LINE_X + LINE_WIDTH * now / game.inst.length, LINE_Y - 8, 3, LINE_HEIGHT + 16, 0xFFF2FFF5, 1);

		for (i => name in [Language.getPhrase('practice_start', 'Start'), Language.getPhrase('practice_end', 'End'), Language.getPhrase('practice_speed', 'Speed')])
		{
			var y:Float = 340 + i * 78;
			addBox(340, y, 600, 64, 0xFF163524, 0.95);
			var label:FlxText = ModSwitchSubState.makeText(370, y + 14, 0, name, 32);
			names.push(label);
			add(label);
			var value:FlxText = ModSwitchSubState.makeText(620, y + 14, 290, '', 32);
			value.alignment = RIGHT;
			values.push(value);
			add(value);
		}

		var hint:FlxText = ModSwitchSubState.makeText(0, FlxG.height - 76, FlxG.width,
			Language.getPhrase('practice_hint', 'LEFT / RIGHT - Change     MOUSE - Select on the line\nENTER - Start     ESC - Back'), 20);
		hint.alignment = CENTER;
		add(hint);
		FlxG.mouse.visible = true;
		refresh();
	}

	override function destroy()
	{
		FlxG.mouse.visible = false;
		super.destroy();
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

	public static function formatTime(time:Float):String
		return FlxStringUtil.formatTime(Math.floor(time / 100) / 10, false);

	function refresh()
	{
		start = FlxMath.bound(start, 0, songEnd - MIN_LENGTH);
		end = FlxMath.bound(end, start + MIN_LENGTH, songEnd);
		values[0].text = formatTime(start);
		values[1].text = formatTime(end);
		values[2].text = Math.round(rate * 100) + '%';
		for (i in 0...values.length)
		{
			var arrows:Bool = i == curSelected;
			if(arrows) values[i].text = '< ' + values[i].text + ' >';
			names[i].color = values[i].color = arrows ? 0xFFC6FF4A : 0xFFF2FFF5;
		}
		var full:Float = PlayState.instance.inst.length;
		selection.x = LINE_X + LINE_WIDTH * start / full;
		selection.scale.x = LINE_WIDTH * (end - start) / full;
	}

	function change(seconds:Float)
	{
		switch(curSelected)
		{
			case 0:
				start = FlxMath.bound(start + seconds * 1000, 0, songEnd - MIN_LENGTH);
				if(end < start + MIN_LENGTH) end = start + MIN_LENGTH;
			case 1:
				end = FlxMath.bound(end + seconds * 1000, MIN_LENGTH, songEnd);
				if(start > end - MIN_LENGTH) start = end - MIN_LENGTH;
		}
		refresh();
	}

	var pressedAt:Float = -1;
	var opened:Bool = false;
	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if(!opened) // the ENTER that opened it must not start the part
		{
			opened = true;
			return;
		}

		if(controls.UI_UP_P || controls.UI_DOWN_P)
		{
			curSelected = FlxMath.wrap(curSelected + (controls.UI_UP_P ? -1 : 1), 0, values.length - 1);
			FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
			refresh();
		}

		if(controls.UI_LEFT_P || controls.UI_RIGHT_P)
		{
			var side:Int = controls.UI_LEFT_P ? -1 : 1;
			holdTime = 0;
			if(curSelected == 2)
			{
				rate = FlxMath.bound(Math.round((rate + side * 0.05) * 100) / 100, 0.3, 1.5);
				refresh();
			}
			else change(side);
			FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		}
		else if((controls.UI_LEFT || controls.UI_RIGHT) && curSelected < 2)
		{
			holdTime += elapsed;
			if(holdTime > 0.5) change(20 * elapsed * (controls.UI_LEFT ? -1 : 1));
		}

		// the part can be drawn with the mouse
		var mouse:FlxPoint = FlxG.mouse.getScreenPosition(cameras[0]);
		var time:Float = FlxMath.bound((mouse.x - LINE_X) / LINE_WIDTH, 0, 1) * PlayState.instance.inst.length;
		if(FlxG.mouse.justPressed && mouse.y > LINE_Y - 10 && mouse.y < LINE_Y + LINE_HEIGHT + 10) pressedAt = time;
		if(pressedAt >= 0)
		{
			start = Math.min(pressedAt, time);
			end = Math.max(pressedAt, time);
			refresh();
			if(!FlxG.mouse.pressed) pressedAt = -1;
		}
		mouse.put();

		if(controls.BACK)
		{
			FlxG.sound.play(Paths.sound('cancelMenu'));
			close();
		}
		else if(controls.ACCEPT)
		{
			PlayState.practice = {song: PlayState.getPracticeName(), start: start, end: end, rate: rate, loops: 0, lastMisses: -1};
			FlxG.sound.play(Paths.sound('confirmMenu'), 0.6);
			PauseSubState.restartSong(true);
		}
	}
}

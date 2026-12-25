package substates;

import flixel.math.FlxRect;
import openfl.display.BitmapData;

/**
 * Easy Engine: quick choice of a mod, opened with TAB in the main menu.
 * Mods of Psych Engine and Codename Engine are in the same list.
 */
class ModSwitchSubState extends MusicBeatSubstate
{
	static inline var ROW_HEIGHT:Int = 104;
	static inline var LIST_Y:Int = 120;
	static inline var LIST_HEIGHT:Int = 520;
	static inline var ROW_WIDTH:Int = 760;

	var rows:Array<ModRow> = [];
	var curSelected:Int = 0;
	var scroll:Float = 0;
	var leaving:Bool = false;
	var emptyText:FlxText;
	var onClose:Void->Void;

	public function new(?onClose:Void->Void)
	{
		super();
		this.onClose = onClose;
	}

	override function create()
	{
		super.create();
		cameras = [FlxG.cameras.list[FlxG.cameras.list.length - 1]];

		var bg:FlxSprite = new FlxSprite().makeGraphic(1, 1, 0xFF08120C);
		bg.scale.set(FlxG.width, FlxG.height);
		bg.updateHitbox();
		bg.scrollFactor.set();
		bg.alpha = 0;
		add(bg);
		FlxTween.tween(bg, {alpha: 0.82}, 0.25, {ease: FlxEase.quadOut});

		var title:FlxText = makeText(0, 34, FlxG.width, Language.getPhrase('mod_switch_title', 'CHOOSE A MOD'), 44);
		title.alignment = CENTER;
		title.color = 0xFF3DDC6B;
		add(title);

		var current:String = Mods.getChosenMod();
		var folders:Array<String> = Mods.parseList(true).all.copy();
		folders.push(''); // play without mods
		for (i => folder in folders)
		{
			var row:ModRow = new ModRow(folder, ROW_WIDTH, ROW_HEIGHT - 10, folder == current);
			row.screenCenter(X);
			row.scrollFactor.set();
			rows.push(row);
			add(row);
			if(folder == current) curSelected = i;
		}

		var hint:FlxText = makeText(0, FlxG.height - 46, FlxG.width, Language.getPhrase('mod_switch_hint', 'ENTER - Play this mod     ESC - Back'), 20);
		hint.alignment = CENTER;
		add(hint);

		FlxG.mouse.visible = true;
		changeSelection();
		scroll = getTargetScroll();
		placeRows();
	}

	public static function makeText(x:Float, y:Float, width:Float, text:String, size:Int):FlxText
	{
		var label:FlxText = new FlxText(x, y, width, text, size);
		label.setFormat(Paths.font('vcr.ttf'), size, 0xFFF2FFF5, LEFT, FlxTextBorderStyle.OUTLINE, 0xFF08120C);
		label.borderSize = 2;
		label.scrollFactor.set();
		label.antialiasing = ClientPrefs.data.antialiasing;
		return label;
	}

	function getTargetScroll():Float
	{
		var max:Float = Math.max(0, rows.length * ROW_HEIGHT - LIST_HEIGHT);
		return FlxMath.bound(curSelected * ROW_HEIGHT - (LIST_HEIGHT - ROW_HEIGHT) / 2, 0, max);
	}

	function placeRows()
	{
		for (i => row in rows)
		{
			row.y = LIST_Y + i * ROW_HEIGHT - scroll;
			// rows disappear softly at the edges of the list
			var outside:Float = Math.max(LIST_Y - row.y, row.y + ROW_HEIGHT - 10 - (LIST_Y + LIST_HEIGHT));
			row.setVisibility(FlxMath.bound(1 - outside / 60, 0, 1));
		}
	}

	function changeSelection(change:Int = 0)
	{
		curSelected = FlxMath.wrap(curSelected + change, 0, rows.length - 1);
		for (i => row in rows) row.setSelected(i == curSelected);
		if(change != 0) FlxG.sound.play(Paths.sound('scrollMenu'), 0.6);
	}

	var opened:Bool = false;
	override function update(elapsed:Float)
	{
		super.update(elapsed);
		scroll = FlxMath.lerp(getTargetScroll(), scroll, Math.exp(-elapsed * 14));
		placeRows();
		if(leaving) return;
		if(!opened) // the TAB that opened the list must not close it
		{
			opened = true;
			return;
		}

		if(controls.UI_UP_P) changeSelection(-1);
		if(controls.UI_DOWN_P) changeSelection(1);
		if(FlxG.mouse.wheel != 0) changeSelection(-FlxG.mouse.wheel > 0 ? 1 : -1);

		var clicked:Bool = false;
		if(FlxG.mouse.justPressed)
		{
			for (i => row in rows)
			{
				if(!row.isVisible() || !FlxG.mouse.overlaps(row, cameras[0])) continue;
				if(i == curSelected) clicked = true;
				else changeSelection(i - curSelected);
				break;
			}
		}

		if(controls.BACK || FlxG.keys.justPressed.TAB)
		{
			FlxG.sound.play(Paths.sound('cancelMenu'));
			FlxG.mouse.visible = false;
			if(onClose != null) onClose();
			close();
		}
		else if(controls.ACCEPT || clicked) choose(rows[curSelected].folder);
	}

	function choose(folder:String)
	{
		leaving = true;
		FlxG.mouse.visible = false;
		FlxG.sound.play(Paths.sound('confirmMenu'));
		Mods.chooseMod(folder);

		// the game starts again with the music, title and menus of the mod
		states.TitleState.initialized = false;
		states.TitleState.closedState = false;
		if(FlxG.sound.music != null) FlxG.sound.music.fadeOut(0.3);
		if(states.FreeplayState.vocals != null)
		{
			states.FreeplayState.vocals.fadeOut(0.3);
			states.FreeplayState.vocals = null;
		}
		cameras[0].fade(FlxColor.BLACK, 0.5, false, FlxG.resetGame, false);
	}
}

class ModRow extends FlxSpriteGroup
{
	public var folder:String;

	var back:FlxSprite;
	var line:FlxSprite;
	var icon:FlxSprite;
	var texts:Array<FlxText> = [];
	var isSelected:Bool = false;

	public function new(folder:String, rowWidth:Int, rowHeight:Int, isCurrent:Bool)
	{
		super();
		this.folder = folder;

		back = makeBox(rowWidth, rowHeight, 0xFF163524);
		add(back);
		line = makeBox(8, rowHeight, 0xFFC6FF4A);
		add(line);

		icon = new FlxSprite();
		icon.antialiasing = ClientPrefs.data.antialiasing;
		loadModIcon(icon, folder);
		icon.setGraphicSize(76, 76);
		icon.updateHitbox();
		icon.setPosition(22, (rowHeight - 76) / 2);
		add(icon);

		var name:String = Language.getPhrase('mod_switch_none', 'No mods');
		var info:String = Language.getPhrase('mod_switch_none_info', 'Only the songs of the game');
		if(folder.length > 0)
		{
			var pack:Dynamic = Mods.getPack(folder);
			name = (pack != null && pack.name != null) ? Std.string(pack.name) : folder;
			info = CodenameMods.isCodename(folder) ? 'Codename Engine' : 'Psych Engine';
			var played:Float = backend.GameStats.getMod(folder).time;
			if(played > 0) info += '  |  ' + backend.GameStats.formatTime(played);
			if(pack != null && pack.description != null) info += '  |  ' + Std.string(pack.description).replace('\n', ' ');
		}

		addText(116, 18, name, 28, rowWidth - 300);
		addText(116, 56, info, 16, rowWidth - 140).color = 0xFF9BC9AA;
		if(isCurrent)
		{
			var label:FlxText = addText(rowWidth - 180, 20, Language.getPhrase('mod_switch_current', 'PLAYING NOW'), 16, 165);
			label.alignment = RIGHT;
			label.color = 0xFFC6FF4A;
		}
	}

	static function makeBox(width:Int, height:Int, color:FlxColor):FlxSprite
	{
		var box:FlxSprite = new FlxSprite().makeGraphic(1, 1, color);
		box.scale.set(width, height);
		box.updateHitbox();
		return box;
	}

	// one line, what does not fit gets "..."
	function addText(x:Float, y:Float, text:String, size:Int, maxWidth:Float):FlxText
	{
		var label:FlxText = ModSwitchSubState.makeText(x, y, 0, text, size);
		while(label.width > maxWidth && text.length > 1)
		{
			text = text.substr(0, text.length - 1);
			label.text = text.trim() + '...';
		}
		if(maxWidth == 165) label.fieldWidth = maxWidth;
		texts.push(label);
		add(label);
		return label;
	}

	public static function loadModIcon(icon:FlxSprite, folder:String)
	{
		var path:String = folder.length > 0 ? Mods.getIcon(folder) : null;
		var bitmap:BitmapData = path != null ? BitmapData.fromFile(path) : null;
		if(bitmap == null)
		{
			icon.loadGraphic(Paths.image(folder.length > 0 ? 'unknownMod' : 'easyIcon'));
			return;
		}

		// avatars and health icons can have more than one frame next to each other
		var size:Int = Std.int(Math.min(bitmap.width, bitmap.height));
		var isPack:Bool = path.endsWith('pack.png') || path.endsWith('pack-pixel.png');
		if(isPack && bitmap.width % 150 == 0 && bitmap.height % 150 == 0) size = 150;
		icon.antialiasing = icon.antialiasing && size >= 76 && !path.endsWith('-pixel.png');
		icon.loadGraphic(Paths.cacheBitmap(path, bitmap), true, size, size);
		if(!isPack) return;

		var pack:Dynamic = Mods.getPack(folder);
		icon.animation.add('icon', [for (i in 0...icon.frames.frames.length) i], (pack != null && pack.iconFramerate != null) ? pack.iconFramerate : 10);
		icon.animation.play('icon');
	}

	public function setSelected(value:Bool)
	{
		isSelected = value;
		back.color = FlxColor.WHITE;
		back.makeGraphic(1, 1, value ? 0xFF1F6B3C : 0xFF163524);
		line.visible = value;
	}

	public function setVisibility(value:Float)
	{
		visible = value > 0.01;
		back.alpha = 0.9 * value;
		line.alpha = value;
		icon.alpha = value * (isSelected ? 1 : 0.75);
		for (text in texts) text.alpha = value * (isSelected ? 1 : 0.75);
	}

	public function isVisible():Bool return visible && back.alpha > 0.4;
}

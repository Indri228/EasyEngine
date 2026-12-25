package substates;

import states.MainMenuState;

/** Easy Engine: "a new version is out" with snow and lights */
class OutdatedSubState extends MusicBeatSubstate
{
	public static var updateVersion:String = MainMenuState.easyEngineVersion;

	static var checked:Bool = false;
	/** Asks GitHub for the newest version, the game does not wait for the answer */
	public static function check()
	{
		if(checked || !ClientPrefs.data.checkForUpdates) return;
		checked = true;
		sys.thread.Thread.create(function() try updateVersion = CoolUtil.checkForUpdates() catch(e:Dynamic) trace(e));
	}

	static function isNewer(version:String):Bool
	{
		if(!~/^\d+(\.\d+)*$/.match(version)) return false; // not a version, a page of an error for example
		var theirs:Array<Int> = [for (part in version.split('.')) Std.parseInt(part)];
		var ours:Array<Int> = [for (part in MainMenuState.easyEngineVersion.split('.')) Std.parseInt(part)];
		for (i in 0...Std.int(Math.max(theirs.length, ours.length)))
		{
			var a:Int = i < theirs.length ? theirs[i] : 0;
			var b:Int = i < ours.length ? ours[i] : 0;
			if(a != b) return a > b;
		}
		return false;
	}

	static inline var PANEL_X:Int = 240;
	static inline var PANEL_Y:Int = 150;
	static inline var PANEL_WIDTH:Int = 800;
	static inline var PANEL_HEIGHT:Int = 430;

	/** -updatewindow is a test key: shows the window without a new version */
	public static function isNeeded():Bool
		return isNewer(updateVersion) || EasyMods.hasArg('-updatewindow');

	var leaving:Bool = false;
	var time:Float = 0;
	var group:FlxSpriteGroup;
	var bg:FlxSprite;
	var lights:Array<FlxSprite> = [];
	var flakes:Array<FlxSprite> = [];
	var buttons:Array<FlxSprite> = [];

	override function create()
	{
		super.create();
		cameras = [FlxG.cameras.list[FlxG.cameras.list.length - 1]];

		bg = new FlxSprite().makeGraphic(1, 1, 0xFF08120C);
		bg.scale.set(FlxG.width, FlxG.height);
		bg.updateHitbox();
		bg.scrollFactor.set();
		bg.alpha = 0;
		add(bg);
		FlxTween.tween(bg, {alpha: 0.85}, 0.4);

		var isNewYear:Bool = EasyMods.isNewYear();
		if(isNewYear) for (i in 0...50)
		{
			var flake:FlxSprite = new FlxSprite(FlxG.random.float(0, FlxG.width), FlxG.random.float(-FlxG.height, 0)).loadGraphic(Paths.image('christmas/flake'));
			var size:Float = FlxG.random.float(0.3, 1);
			flake.antialiasing = ClientPrefs.data.antialiasing;
			flake.scale.set(size, size);
			flake.alpha = 0.3 + size * 0.5;
			flake.scrollFactor.set();
			flake.velocity.y = 40 + size * 70;
			flake.angularVelocity = FlxG.random.float(-50, 50);
			flake.ID = i;
			flakes.push(flake);
			add(flake);
		}

		group = new FlxSpriteGroup();
		group.scrollFactor.set();
		add(group);
		addBox(PANEL_X - 5, PANEL_Y - 5, PANEL_WIDTH + 10, PANEL_HEIGHT + 10, 0xFF3DDC6B);
		addBox(PANEL_X, PANEL_Y, PANEL_WIDTH, PANEL_HEIGHT, 0xFF0E1F16);

		if(isNewYear) addBox(PANEL_X - 10, PANEL_Y - 4, PANEL_WIDTH + 20, 5, 0xFF10160F);
		if(isNewYear) for (i in 0...16)
		{
			var light:FlxSprite = new FlxSprite(PANEL_X + i * 50, PANEL_Y - 14);
			light.loadGraphic(Paths.image('christmas/lights'), true, 50, 56);
			light.animation.add('on', [i % 4], 0, false);
			light.animation.add('off', [4 + i % 4], 0, false);
			light.animation.play('on');
			light.antialiasing = ClientPrefs.data.antialiasing;
			lights.push(light);
			group.add(light);
		}

		var hat:FlxSprite = new FlxSprite(PANEL_X - 82, PANEL_Y - 108).loadGraphic(Paths.image('christmas/hat'));
		hat.antialiasing = ClientPrefs.data.antialiasing;
		hat.angle = -16;
		hat.flipX = true;
		if(isNewYear) group.add(hat);

		addText(PANEL_Y + 62, Language.getPhrase('update_title', 'A NEW VERSION IS OUT!'), 42, 0xFFC6FF4A);
		addText(PANEL_Y + 134, MainMenuState.easyEngineVersion + '  >  ' + updateVersion, 50, 0xFFF2FFF5);
		addText(PANEL_Y + 212, Language.getPhrase('update_info', 'Easy Engine got an update. The download page opens in the browser.'), 20, 0xFF9BC9AA);
		addButton(PANEL_X + 50, Language.getPhrase('update_yes', 'ENTER - Download'), 0xFFB8283A);
		addButton(PANEL_X + 420, Language.getPhrase('update_no', 'ESC - Later'), 0xFF1F6B3C);
		addText(PANEL_Y + 382, Language.getPhrase('update_hint', 'You can turn this message off in Options - Gameplay'), 16, 0xFF6FA383);

		group.y = -FlxG.height;
		FlxTween.tween(group, {y: 0}, 0.6, {ease: FlxEase.backOut});
		FlxG.mouse.visible = true;
	}

	function addBox(x:Float, y:Float, width:Float, height:Float, color:FlxColor):FlxSprite
	{
		var box:FlxSprite = new FlxSprite(x, y).makeGraphic(1, 1, color);
		box.scale.set(width, height);
		box.updateHitbox();
		group.add(box);
		return box;
	}

	function addText(y:Float, text:String, size:Int, color:FlxColor)
	{
		var label:FlxText = ModSwitchSubState.makeText(PANEL_X + 20, y, 0, text, size);
		while(label.width > PANEL_WIDTH - 40 && label.size > 12) label.size--;
		label.fieldWidth = PANEL_WIDTH - 40;
		label.alignment = CENTER;
		label.color = color;
		group.add(label);
	}

	function addButton(x:Float, text:String, color:FlxColor)
	{
		addBox(x - 3, PANEL_Y + 287, 336, 66, 0xFFF2FFF5);
		buttons.push(addBox(x, PANEL_Y + 290, 330, 60, color));
		var label:FlxText = ModSwitchSubState.makeText(x, PANEL_Y + 306, 330, text, 26);
		label.alignment = CENTER;
		group.add(label);
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		time += elapsed;
		for (i => light in lights) light.animation.play((i + Std.int(time * 2)) % 3 == 0 ? 'off' : 'on');
		for (flake in flakes)
		{
			flake.x += Math.sin(time + flake.ID) * 20 * elapsed;
			if(flake.y > FlxG.height) flake.setPosition(FlxG.random.float(0, FlxG.width), -40);
		}
		if(leaving) return;

		var clicked:Int = -1;
		for (i => button in buttons)
		{
			var over:Bool = FlxG.mouse.overlaps(button, cameras[0]);
			button.alpha = over ? 0.8 : 1;
			if(over && FlxG.mouse.justPressed) clicked = i;
		}
		if(controls.ACCEPT || clicked == 0)
		{
			CoolUtil.browserLoad('https://github.com/Indri228/EasyEngine/releases');
			leave('confirmMenu');
		}
		else if(controls.BACK || clicked == 1) leave('cancelMenu');
	}

	function leave(sound:String)
	{
		leaving = true;
		FlxG.mouse.visible = false;
		FlxG.sound.play(Paths.sound(sound));
		for (flake in flakes) FlxTween.tween(flake, {alpha: 0}, 0.4);
		FlxTween.tween(bg, {alpha: 0}, 0.4);
		FlxTween.tween(group, {y: FlxG.height}, 0.5, {ease: FlxEase.backIn, onComplete: function(_)
		{
			FlxG.state.persistentUpdate = true;
			close();
		}});
	}
}
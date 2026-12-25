package substates;

import backend.ScriptErrors;

/** Easy Engine: the errors of the scripts one by one, opened with F1 */
class ScriptErrorsSubState extends MusicBeatSubstate
{
	var curSelected:Int = 0;
	var title:FlxText;
	var place:FlxText;
	var explanation:FlxText;
	var code:Array<FlxText> = [];
	var codeBack:FlxSprite;
	var codeLine:FlxSprite;
	var message:FlxText;
	var buttons:Array<{back:FlxSprite, label:FlxText, click:Void->Void}> = [];
	var copyText:String;

	var stateUpdated:Bool;
	var mouseShown:Bool;

	override function create()
	{
		super.create();
		cameras = [FlxG.cameras.list[FlxG.cameras.list.length - 1]];
		stateUpdated = FlxG.state.persistentUpdate;
		mouseShown = FlxG.mouse.visible;
		FlxG.state.persistentUpdate = false;
		FlxG.mouse.visible = true;
		curSelected = ScriptErrors.list.length - 1; // the newest one

		addBox(0, 0, FlxG.width, FlxG.height, 0xFF08120C, 0.9);
		addBox(60, 40, FlxG.width - 120, FlxG.height - 80, 0xFF163524, 1);
		addBox(60, 40, FlxG.width - 120, 5, 0xFF3DDC6B, 1);

		title = addText(90, 62, 30, 0xFF3DDC6B);
		place = addText(90, 112, 22, 0xFFC6FF4A);
		explanation = addText(90, 170, 28, 0xFFF2FFF5);
		codeBack = addBox(90, 330, FlxG.width - 180, 126, 0xFF0E1F16, 1);
		codeLine = addBox(90, 370, FlxG.width - 180, 40, 0xFF6B2A33, 1);
		for (i in 0...3) code.push(addText(104, 338 + i * 40, 20, 0xFFF2FFF5));
		message = addText(90, 474, 18, 0xFF9BC9AA);

		copyText = Language.getPhrase('errors_copy', 'C - Copy');
		addButton(90, copyText, copy);
		if(Std.isOfType(FlxG.state, PlayState)) addButton(440, Language.getPhrase('errors_reload', 'F6 - Reload the scripts'), reload);
		addButton(790, Language.getPhrase('errors_back', 'ESC - Back'), leave);
		show();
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

	function addText(x:Float, y:Float, size:Int, color:FlxColor):FlxText
	{
		var label:FlxText = ModSwitchSubState.makeText(x, y, FlxG.width - x * 2, '', size);
		label.color = color;
		add(label);
		return label;
	}

	function addButton(x:Float, text:String, click:Void->Void)
	{
		var back:FlxSprite = addBox(x, 604, 330, 50, 0xFF1F6B3C, 1);
		var label:FlxText = ModSwitchSubState.makeText(x, 616, 330, text, 22);
		label.alignment = CENTER;
		add(label);
		buttons.push({back: back, label: label, click: click});
	}

	static function cut(text:String, length:Int):String
		return text.length > length ? text.substr(0, length - 3) + '...' : text;

	function show()
	{
		var error:ScriptError = ScriptErrors.list[curSelected];
		if(error == null)
		{
			close();
			return;
		}

		title.text = Language.getPhrase('errors_title', 'SCRIPT ERROR {1} OF {2}', [curSelected + 1, ScriptErrors.list.length])
			+ (ScriptErrors.list.length > 1 ? '     ' + Language.getPhrase('errors_next', 'UP / DOWN - Others') : '');
		place.text = error.file + (error.line > 0 ? '  -  ' + Language.getPhrase('errors_line', 'line {1}', [error.line]) : '')
			+ (error.count > 1 ? '  (x${error.count})' : '');
		explanation.text = ScriptErrors.explain(error.message);

		var lines = ScriptErrors.getCode(error);
		codeBack.visible = lines != null;
		codeLine.visible = false;
		for (i => label in code)
		{
			label.visible = lines != null && i < lines.length;
			if(!label.visible) continue;
			label.text = cut(lines[i].line + ':  ' + lines[i].text, 88);
			if(lines[i].line != error.line) continue;
			codeLine.visible = true;
			codeLine.y = label.y - 6;
		}
		message.text = cut((error.func != null && error.func.length > 0 ? error.func + ': ' : '') + error.message, 420);
		buttons[0].label.text = copyText;
	}

	function copy()
	{
		lime.system.Clipboard.text = ScriptErrors.toText(ScriptErrors.list[curSelected]);
		buttons[0].label.text = Language.getPhrase('errors_copied', 'Copied!');
		FlxG.sound.play(Paths.sound('confirmMenu'), 0.4);
	}

	function reload()
	{
		if(!Std.isOfType(FlxG.state, PlayState)) return;
		leave();
		PlayState.instance.reloadScripts();
	}

	function leave()
	{
		FlxG.sound.play(Paths.sound('cancelMenu'), 0.6);
		close();
	}

	override function destroy()
	{
		if(FlxG.state != null) FlxG.state.persistentUpdate = stateUpdated;
		FlxG.mouse.visible = mouseShown;
		super.destroy();
	}

	var opened:Bool = false;
	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if(!opened) // the F1 that opened it must not close it
		{
			opened = true;
			return;
		}

		if(controls.UI_UP_P || controls.UI_DOWN_P)
		{
			curSelected = FlxMath.wrap(curSelected + (controls.UI_UP_P ? -1 : 1), 0, ScriptErrors.list.length - 1);
			FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
			show();
		}

		for (button in buttons)
		{
			var over:Bool = FlxG.mouse.overlaps(button.back, cameras[0]);
			button.back.alpha = over ? 1 : 0.75;
			if(over && FlxG.mouse.justPressed)
			{
				button.click();
				return;
			}
		}
		if(FlxG.keys.justPressed.C) copy();
		else if(FlxG.keys.justPressed.F6) reload();
		else if(controls.BACK || FlxG.keys.justPressed.F1) leave();
	}
}

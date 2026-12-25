package substates;

/** Easy Engine: "delete this mod?", the folder goes to the recycle bin of Windows */
class ModDeleteSubState extends MusicBeatSubstate
{
	var name:String;
	var info:String;
	var onYes:Void->Void;
	var isYes:Bool = false;
	var buttons:Array<{back:FlxSprite, label:FlxText}> = [];

	public function new(name:String, info:String, onYes:Void->Void)
	{
		super();
		this.name = name;
		this.info = info;
		this.onYes = onYes;
	}

	override function create()
	{
		super.create();
		cameras = [FlxG.cameras.list[FlxG.cameras.list.length - 1]];
		addBox(0, 0, FlxG.width, FlxG.height, 0xFF08120C, 0.8);
		addBox(290, 210, 700, 300, 0xFF163524, 1);
		addBox(290, 210, 700, 5, 0xFFB23A48, 1);
		addText(235, Language.getPhrase('mod_delete_title', 'Delete this mod?'), 34, 0xFFF2FFF5);
		addText(290, name, 28, 0xFFC6FF4A);
		addText(332, info, 20, 0xFF9BC9AA);
		addText(364, Language.getPhrase('mod_delete_info', 'It goes to the recycle bin, you can bring it back from there.'), 18, 0xFF9BC9AA);
		for (i => text in [Language.getPhrase('mod_delete_no', 'No'), Language.getPhrase('mod_delete_yes', 'Delete')])
		{
			var back:FlxSprite = addBox(340 + i * 320, 420, 280, 60, i == 0 ? 0xFF1F6B3C : 0xFFB23A48, 1);
			var label:FlxText = ModSwitchSubState.makeText(back.x, 434, 280, text, 28);
			label.alignment = CENTER;
			add(label);
			buttons.push({back: back, label: label});
		}
		refresh();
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

	function addText(y:Float, text:String, size:Int, color:FlxColor)
	{
		var label:FlxText = ModSwitchSubState.makeText(310, y, 0, text, size);
		while(label.width > 660 && label.size > 12) label.size--;
		label.fieldWidth = 660;
		label.alignment = CENTER;
		label.color = color;
		add(label);
	}

	function refresh()
	{
		for (i => button in buttons)
		{
			var chosen:Bool = (i == 1) == isYes;
			button.back.alpha = chosen ? 1 : 0.35;
			button.label.alpha = chosen ? 1 : 0.6;
		}
	}

	var opened:Bool = false;
	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if(!opened) // the click that opened it must not press a button
		{
			opened = true;
			return;
		}

		if(controls.UI_LEFT_P || controls.UI_RIGHT_P)
		{
			isYes = !isYes;
			FlxG.sound.play(Paths.sound('scrollMenu'), 0.6);
			refresh();
		}

		var pressed:Bool = controls.ACCEPT;
		for (i => button in buttons)
		{
			if((!FlxG.mouse.justMoved && !FlxG.mouse.justPressed) || !FlxG.mouse.overlaps(button.back, cameras[0])) continue;
			isYes = i == 1;
			refresh();
			if(FlxG.mouse.justPressed) pressed = true;
		}

		if(controls.BACK || (pressed && !isYes))
		{
			FlxG.sound.play(Paths.sound('cancelMenu'));
			close();
		}
		else if(pressed)
		{
			close();
			onYes();
		}
	}
}

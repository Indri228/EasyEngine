package objects;

import flixel.group.FlxGroup;

/** Easy Engine: falling snow, for the New Year look of the menus */
class MenuSnow extends FlxTypedGroup<FlxSprite>
{
	var time:Float = 0;

	public function new(count:Int, minSize:Float, maxSize:Float, alpha:Float)
	{
		super();
		if(ClientPrefs.data.lowQuality) count = Std.int(count / 2);
		for (i in 0...count)
		{
			var size:Float = FlxG.random.float(minSize, maxSize);
			var flake:FlxSprite = new FlxSprite(FlxG.random.float(-30, FlxG.width), FlxG.random.float(-30, FlxG.height)).loadGraphic(Paths.image('christmas/flake'));
			flake.antialiasing = ClientPrefs.data.antialiasing;
			flake.scale.set(size, size);
			flake.alpha = alpha;
			flake.scrollFactor.set();
			flake.velocity.y = 30 + size * 60;
			flake.angularVelocity = FlxG.random.float(-50, 50);
			flake.ID = i;
			add(flake);
		}
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		time += elapsed;
		for (flake in members)
		{
			flake.x += Math.sin(time * 0.8 + flake.ID) * 22 * elapsed;
			if(flake.y > FlxG.height + 10) flake.setPosition(FlxG.random.float(-30, FlxG.width), -40);
		}
	}
}

/** A pile of snow that a button of the menu stands in */
class Snowdrift extends FlxSprite
{
	var item:FlxSprite;
	var size:Float = 0;

	public function new(item:FlxSprite, mirrored:Bool = false)
	{
		super();
		this.item = item;
		loadGraphic(Paths.image('christmas/driftSmall'));
		flipX = mirrored;
		antialiasing = ClientPrefs.data.antialiasing;
		scrollFactor.set();
		follow(1);
	}

	function follow(ratio:Float)
	{
		size = FlxMath.lerp(size, item.frameWidth, ratio);
		scale.x = scale.y = size * 1.08 / frameWidth;
		x = item.x + item.width / 2 - frameWidth / 2;
		// the buttons grow from their middle, the snow stays at their lower edge
		var bottom:Float = item.y + item.height / 2 + item.frameHeight / 2;
		y = FlxMath.lerp(y, bottom - frameHeight * 0.62, ratio);
		alpha = item.alpha;
		visible = item.visible;
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		follow(1 - Math.exp(-elapsed * 18));
	}
}

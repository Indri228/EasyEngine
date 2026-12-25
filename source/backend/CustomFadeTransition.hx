package backend;

import flixel.addons.effects.FlxSkewedSprite;
import flixel.util.FlxGradient;

/**
 * Easy Engine: green stripes with the check mark of the engine close the screen,
 * the option "Transition" brings the black fade of Psych Engine back.
 */
class CustomFadeTransition extends MusicBeatSubstate {
	public static var finishCallback:Void->Void;
	var isTransIn:Bool = false;
	var isFade:Bool = false;

	// black fade
	var transBlack:FlxSprite;
	var transGradient:FlxSprite;

	// stripes
	static inline var STRIPES:Int = 8;
	static inline var SLANT:Float = 130; // how far the slanted stripes go out of the screen
	static inline var ICON_SIZE:Int = 190;
	var greenStripes:Array<FlxSkewedSprite> = [];
	var darkStripes:Array<FlxSkewedSprite> = [];
	var icon:FlxSprite;
	var stripeWidth:Float = 0;
	var startX:Float = 0;
	var viewScale:Float = 1; // the camera can be zoomed
	var time:Float = 0;

	var duration:Float;
	public function new(duration:Float, isTransIn:Bool)
	{
		this.duration = duration;
		this.isTransIn = isTransIn;
		super();
	}

	override function create()
	{
		cameras = [FlxG.cameras.list[FlxG.cameras.list.length-1]];
		isFade = (ClientPrefs.data.transition == 'Fade');
		if(isFade) createFade();
		else createStripes();
		super.create();
	}

	function createStripes()
	{
		viewScale = 1 / Math.max(camera.zoom, 0.001);
		var width:Float = (FlxG.width + SLANT * 2) * viewScale;
		startX = (FlxG.width - width) / 2;
		stripeWidth = width / STRIPES;

		for (list in [greenStripes, darkStripes])
		{
			for (i in 0...STRIPES)
			{
				var color:FlxColor = list == darkStripes ? 0xFF0E1F16 : (i % 2 == 0 ? 0xFF3DDC6B : 0xFFC6FF4A);
				var stripe:FlxSkewedSprite = new FlxSkewedSprite();
				stripe.makeGraphic(1, 1, color);
				stripe.skew.x = -15;
				stripe.scrollFactor.set();
				list.push(stripe);
				add(stripe);
			}
		}

		icon = new FlxSprite().loadGraphic(Paths.image('easyIcon'));
		icon.antialiasing = ClientPrefs.data.antialiasing;
		icon.scrollFactor.set();
		icon.screenCenter();
		add(icon);
		placeStripes();
	}

	function placeStripes()
	{
		var progress:Float = duration > 0 ? FlxMath.bound(time / duration, 0, 1) : 1;
		for (i in 0...STRIPES)
		{
			var delay:Float = i / STRIPES * 0.35;
			// the green one is always seen at the edge of the dark one
			placeStripe(greenStripes[i], i, progress - delay - (isTransIn ? 0.1 : 0));
			placeStripe(darkStripes[i], i, progress - delay - (isTransIn ? 0 : 0.1));
		}

		var size:Float = isTransIn ? 1 - FlxEase.quadIn(FlxMath.bound(progress / 0.35, 0, 1)) : FlxEase.backOut(FlxMath.bound((progress - 0.5) / 0.5, 0, 1));
		icon.visible = size > 0.01;
		size *= ICON_SIZE / icon.frameWidth * viewScale;
		icon.scale.set(size, size);
	}

	function placeStripe(stripe:FlxSkewedSprite, num:Int, progress:Float)
	{
		progress = FlxEase.quadInOut(FlxMath.bound(progress / 0.55, 0, 1));
		var width:Float = (stripeWidth + 2) * (isTransIn ? 1 - progress : progress);
		stripe.visible = width > 0.5;
		stripe.scale.set(width, (FlxG.height + 40) * viewScale);
		stripe.updateHitbox();
		stripe.x = startX + stripeWidth * num + (isTransIn ? stripeWidth + 2 - width : 0); // closes to the right, opens to the right
		stripe.y = (FlxG.height - stripe.height) / 2;
	}

	function createFade()
	{
		var width:Int = Std.int(FlxG.width / Math.max(camera.zoom, 0.001));
		var height:Int = Std.int(FlxG.height / Math.max(camera.zoom, 0.001));
		transGradient = FlxGradient.createGradientFlxSprite(1, height, (isTransIn ? [0x0, FlxColor.BLACK] : [FlxColor.BLACK, 0x0]));
		transGradient.scale.x = width;
		transGradient.updateHitbox();
		transGradient.scrollFactor.set();
		transGradient.screenCenter(X);
		add(transGradient);

		transBlack = new FlxSprite().makeGraphic(1, 1, FlxColor.BLACK);
		transBlack.scale.set(width, height + 400);
		transBlack.updateHitbox();
		transBlack.scrollFactor.set();
		transBlack.screenCenter(X);
		add(transBlack);

		if(isTransIn)
			transGradient.y = transBlack.y - transBlack.height;
		else
			transGradient.y = -transGradient.height;
	}

	override function update(elapsed:Float) {
		super.update(elapsed);

		if(isFade)
		{
			updateFade(elapsed);
			return;
		}

		var finished:Bool = time >= duration; // the last frame must be seen before the next menu loads
		time += Math.min(elapsed, 0.05); // no jump after a long loading
		placeStripes();
		if(finished) close();
	}

	function updateFade(elapsed:Float)
	{
		final height:Float = FlxG.height * Math.max(camera.zoom, 0.001);
		final targetPos:Float = transGradient.height + 50 * Math.max(camera.zoom, 0.001);
		if(duration > 0)
			transGradient.y += (height + targetPos) * elapsed / duration;
		else
			transGradient.y = (targetPos) * elapsed;

		if(isTransIn)
			transBlack.y = transGradient.y + transGradient.height;
		else
			transBlack.y = transGradient.y - transBlack.height;

		if(transGradient.y >= targetPos)
		{
			close();
		}
	}

	// Don't delete this
	override function close():Void
	{
		super.close();

		if(finishCallback != null)
		{
			finishCallback();
			finishCallback = null;
		}
	}
}

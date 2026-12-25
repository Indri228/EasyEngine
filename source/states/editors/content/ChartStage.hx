package states.editors.content;

/**
 * Easy Engine: small stage in the corner of the chart editor, the one who has the note sings it.
 * The pictures are drawn by tools/chart_stage/draw.ps1
 */
class ChartStage extends FlxSpriteGroup
{
	var opponent:ChartSinger;
	var player:ChartSinger;

	public function new(x:Float, y:Float)
	{
		super(x, y);

		var stage:FlxSprite = new FlxSprite(0, 146).loadGraphic(Paths.image('editors/chartStage'));
		stage.setGraphicSize(320);
		stage.updateHitbox();
		stage.color = ChartSinger.IDLE_COLOR;
		stage.antialiasing = ClientPrefs.data.antialiasing;
		add(stage);

		opponent = new ChartSinger(8, 0, 0);
		add(opponent);
		player = new ChartSinger(158, 0, 1);
		add(player);
		scrollFactor.set();
	}

	public function sing(isPlayer:Bool, direction:Int, seconds:Float)
		(isPlayer ? player : opponent).sing(direction, seconds);

	public function beat()
	{
		opponent.beat();
		player.beat();
	}

	public function stop()
	{
		opponent.stop();
		player.stop();
	}
}

class ChartSinger extends FlxSprite
{
	public static inline var IDLE_COLOR:FlxColor = 0xFFBFF5CF;
	static inline var CELL_WIDTH:Int = 240;
	static inline var CELL_HEIGHT:Int = 250;
	static var poses:Array<String> = ['idle', 'beat', 'sing0', 'sing1', 'sing2', 'sing3']; //left, down, up, right

	var singTime:Float = 0;
	var beatTime:Float = 0;
	var jump:Float = 0;

	public function new(x:Float, y:Float, row:Int)
	{
		super(x, y);
		loadGraphic(Paths.image('editors/chartSingers'), true, CELL_WIDTH, CELL_HEIGHT);
		for (num => pose in poses)
			animation.add(pose, [row * 12 + num * 2, row * 12 + num * 2 + 1], 6);
		animation.play('idle');
		setGraphicSize(154);
		updateHitbox();
		color = IDLE_COLOR;
		antialiasing = ClientPrefs.data.antialiasing;
	}

	public function sing(direction:Int, seconds:Float)
	{
		direction = direction % 4;
		var colors:Array<FlxColor> = ClientPrefs.data.arrowRGB[direction];
		color = (colors != null && colors.length > 0) ? colors[0] : IDLE_COLOR;
		animation.play('sing$direction');
		singTime = seconds;
		jump = 1;
	}

	public function beat()
	{
		if(singTime > 0) return;
		animation.play('beat');
		beatTime = 0.15;
	}

	public function stop()
	{
		singTime = beatTime = 0;
		rest();
	}

	function rest()
	{
		animation.play('idle');
		color = IDLE_COLOR;
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if(singTime > 0)
		{
			singTime -= elapsed;
			if(singTime <= 0) rest();
		}
		else if(beatTime > 0)
		{
			beatTime -= elapsed;
			if(beatTime <= 0) rest();
		}
		jump = Math.max(0, jump - elapsed * 8);
	}

	//every new note is seen even when the direction is the same
	override function draw()
	{
		var oldY:Float = y;
		y -= jump * 6;
		super.draw();
		y = oldY;
	}
}

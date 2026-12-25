package backend;

import flixel.FlxBasic;
import flixel.FlxObject;
import haxe.xml.Access;
import backend.CodenameMods.getFloat;
import backend.CodenameMods.getBool;
import backend.CodenameMods.getColor;
import objects.Character;

typedef CodenamePose = {
	var x:Float;
	var y:Float;
	var scrollX:Float;
	var scrollY:Float;
	var scaleX:Float;
	var scaleY:Float;
	var alpha:Float;
	var angle:Float;
	var flipX:Bool;
	var camxoffset:Float;
	var camyoffset:Float;
}

/**
 * Easy Engine: a stage of a Codename Engine mod (data/stages/<name>.xml)
 */
@:keep
class CodenameStage
{
	public var stageName:String;
	public var stageFile:String;
	public var defaultZoom:Float = 1.05;
	public var startCam:{x:Null<Float>, y:Null<Float>} = {x: null, y: null};
	public var stageSprites:Map<String, FlxSprite> = [];
	public var characterPoses:Map<String, CodenamePose> = [];

	var folder:String = '';
	var nodes:Array<Access> = [];
	public var added:Array<FlxBasic> = []; // everything of the stage, from back to front

	public function new(name:String, xml:Access)
	{
		stageName = stageFile = name;
		for (pose in ['boyfriend', 'girlfriend', 'dad']) characterPoses.set(pose, readPose(null, defaultPose(pose)));
		if(xml == null) return;

		if(xml.x.exists('name')) stageName = xml.x.get('name');
		defaultZoom = getFloat(xml, 'zoom', defaultZoom);
		if(xml.x.exists('startCamPosX')) startCam.x = getFloat(xml, 'startCamPosX');
		if(xml.x.exists('startCamPosY')) startCam.y = getFloat(xml, 'startCamPosY');
		if(xml.x.exists('folder'))
		{
			folder = xml.x.get('folder');
			if(folder.length > 0 && !folder.endsWith('/')) folder += '/';
		}

		for (node in xml.elements)
		{
			switch(node.name)
			{
				case 'high-memory': if(!ClientPrefs.data.lowQuality) for (child in node.elements) nodes.push(child);
				case 'low-memory': if(ClientPrefs.data.lowQuality) for (child in node.elements) nodes.push(child);
				default: nodes.push(node);
			}
		}

		for (node in nodes)
		{
			var pose:String = poseName(node);
			if(pose != null) characterPoses.set(pose, readPose(node, defaultPose(pose)));
		}
	}

	static function poseName(node:Access):String
	{
		return switch(node.name)
		{
			case 'boyfriend', 'bf', 'player': 'boyfriend';
			case 'girlfriend', 'gf': 'girlfriend';
			case 'dad', 'opponent': 'dad';
			case 'character', 'char': node.x.get('name');
			default: null;
		}
	}

	static function defaultPose(name:String):{x:Float, y:Float, scroll:Float, flip:Bool}
	{
		return switch(name)
		{
			case 'boyfriend': {x: 770, y: 100, scroll: 1, flip: true};
			case 'girlfriend': {x: 400, y: 130, scroll: 0.95, flip: false};
			case 'dad': {x: 100, y: 100, scroll: 1, flip: false};
			default: {x: 0, y: 0, scroll: 1, flip: false};
		}
	}

	static function readPose(node:Access, def:{x:Float, y:Float, scroll:Float, flip:Bool}):CodenamePose
	{
		var scroll:Float = getFloat(node, 'scroll', def.scroll);
		var scale:Float = getFloat(node, 'scale', 1);
		return {
			x: getFloat(node, 'x', def.x),
			y: getFloat(node, 'y', def.y),
			scrollX: getFloat(node, 'scrollx', scroll),
			scrollY: getFloat(node, 'scrolly', scroll),
			scaleX: getFloat(node, 'scalex', scale),
			scaleY: getFloat(node, 'scaley', scale),
			alpha: getFloat(node, 'alpha', 1),
			angle: getFloat(node, 'angle'),
			flipX: getBool(node, 'flip', getBool(node, 'flipX', def.flip)),
			camxoffset: getFloat(node, 'camxoffset'),
			camyoffset: getFloat(node, 'camyoffset')
		};
	}

	static function isSprite(node:Access):Bool
		return (node.name == 'sprite' || node.name == 'spr' || node.name == 'sparrow') && node.x.exists('sprite') && node.x.exists('name');

	public function getImages():Array<String>
		return [for (node in nodes) if(isSprite(node)) folder + node.x.get('sprite')];

	// ---------------- BUILDING ----------------
	/**
	 * Puts the stage and the character groups into the song.
	 * @param position where to insert, -1 is the end
	 */
	public function build(game:states.PlayState, position:Int = -1)
	{
		added = [];
		var groups:Map<String, FlxBasic> = ['girlfriend' => game.gfGroup, 'dad' => game.dadGroup, 'boyfriend' => game.boyfriendGroup];
		for (node in nodes)
		{
			var object:FlxBasic = null;
			if(isSprite(node)) object = makeSprite(node);
			else if((node.name == 'box' || node.name == 'solid') && node.x.exists('name')) object = makeBox(node);
			else
			{
				var pose:String = poseName(node);
				if(pose != null && groups.exists(pose))
				{
					object = groups.get(pose);
					groups.remove(pose);
				}
			}
			if(object != null) added.push(object);
		}
		for (name in ['girlfriend', 'dad', 'boyfriend']) if(groups.exists(name)) added.push(groups.get(name));

		for (i => object in added)
		{
			if(position < 0) game.add(object);
			else game.insert(position + i, object);
		}
	}

	/**
	 * Takes the stage out of the song, gives the place where it was
	 */
	public function takeOut(game:states.PlayState):Int
	{
		var position:Int = -1;
		for (object in added)
		{
			var index:Int = game.members.indexOf(object);
			if(index >= 0 && (position < 0 || index < position)) position = index;
			if(index < 0) continue;
			game.remove(object, true);
			if(object != game.gfGroup && object != game.dadGroup && object != game.boyfriendGroup)
			{
				FlxTween.cancelTweensOf(object);
				object.destroy();
			}
		}
		added = [];
		stageSprites = [];
		return position;
	}

	function makeSprite(node:Access):FlxSprite
	{
		var spr:CodenameSprite = new CodenameSprite();
		var image:String = folder + node.x.get('sprite');
		if(!Paths.fileExists('images/$image.png', IMAGE))
		{
			trace('stage $stageFile: no image $image');
			spr.makeGraphic(1, 1, FlxColor.TRANSPARENT);
			spr.visible = false;
		}
		else
		{
			var animated:Bool = false;
			for (ext in ['xml', 'txt', 'json']) if(Paths.fileExists('images/$image.$ext', TEXT)) animated = true;
			if(animated) spr.frames = Paths.getAtlas(image);
			else spr.loadGraphic(Paths.image(image));
		}
		applyNode(spr, node);

		var type:String = node.x.exists('type') ? node.x.get('type').toLowerCase() : 'loop';
		spr.beatInterval = Std.int(Math.max(1, getFloat(node, 'beatInterval', getFloat(node, 'interval', 2))));
		spr.beatOffset = Std.int(getFloat(node, 'beatOffset'));
		var hasAnims:Bool = false;
		for (anim in node.nodes.anim)
		{
			if(!anim.x.exists('name') || !anim.x.exists('anim')) continue;
			hasAnims = true;
			var name:String = anim.x.get('name');
			var animType:String = anim.x.exists('type') ? anim.x.get('type').toLowerCase() : type;
			spr.addAnim(name, anim.x.get('anim'), getFloat(anim, 'fps', 24), getBool(anim, 'loop', animType == 'loop'), CodenameMods.getIndices(anim.x.get('indices')), getFloat(anim, 'x'), getFloat(anim, 'y'));
			if(animType == 'beat' || animType == 'onbeat') spr.beatAnims.push(name);
			if(animType == 'loop' || spr.animation.curAnim == null) spr.playAnim(name, true);
		}
		if(!hasAnims && spr.frames != null && spr.frames.frames.length > 1)
		{
			spr.animation.add('idle', [for (i in 0...spr.frames.frames.length) i], 24, type == 'loop');
			if(type == 'beat' || type == 'onbeat') spr.beatAnims.push('idle');
			spr.playAnim('idle');
		}
		return spr;
	}

	function makeBox(node:Access):FlxSprite
	{
		var spr:CodenameSprite = new CodenameSprite();
		spr.makeSolid(getFloat(node, 'width', 1), getFloat(node, 'height', 1), node.x.exists('color') ? getColor(node.x.get('color').split(',')[0]) : FlxColor.WHITE);
		var x:Float = getFloat(node, 'x');
		var y:Float = getFloat(node, 'y');
		var scroll:Float = getFloat(node, 'scroll', 1);
		spr.setPosition(x, y);
		spr.scrollFactor.set(getFloat(node, 'scrollx', scroll), getFloat(node, 'scrolly', scroll));
		spr.alpha = getFloat(node, 'alpha', 1);
		spr.angle = getFloat(node, 'angle');
		stageSprites.set(node.x.get('name'), spr);
		return spr;
	}

	function applyNode(spr:FlxSprite, node:Access)
	{
		spr.setPosition(getFloat(node, 'x'), getFloat(node, 'y'));
		var scroll:Float = getFloat(node, 'scroll', 1);
		spr.scrollFactor.set(getFloat(node, 'scrollx', scroll), getFloat(node, 'scrolly', scroll));
		spr.antialiasing = getBool(node, 'antialiasing', true) && ClientPrefs.data.antialiasing;
		var scale:Float = getFloat(node, 'scale', 1);
		spr.scale.set(getFloat(node, 'scalex', scale), getFloat(node, 'scaley', scale));
		if(node.x.exists('graphicSize'))
		{
			var size:Int = Std.int(getFloat(node, 'graphicSize'));
			spr.setGraphicSize(size, size);
		}
		if(getBool(node, 'updateHitbox')) spr.updateHitbox();
		spr.flipX = getBool(node, 'flipX');
		spr.flipY = getBool(node, 'flipY');
		spr.alpha = getFloat(node, 'alpha', 1);
		spr.angle = getFloat(node, 'angle');
		if(node.x.exists('color')) spr.color = getColor(node.x.get('color'));
		if(node.x.exists('blend')) spr.blend = psychlua.LuaUtils.blendModeFromString(node.x.get('blend'));

		for (prop in node.nodes.property)
		{
			if(!prop.x.exists('name') || !prop.x.exists('value')) continue;
			var value:Dynamic = prop.x.get('value');
			switch(prop.x.exists('type') ? prop.x.get('type').toLowerCase() : 'string')
			{
				case 'f', 'float', 'number': value = Std.parseFloat(value);
				case 'i', 'int', 'integer', 'color': value = Std.int(getColor(value, 0));
				case 'b', 'bool', 'boolean': value = (value == 'true');
			}
			try
			{
				var path:Array<String> = prop.x.get('name').split('.');
				var object:Dynamic = spr;
				while(path.length > 1) object = Reflect.getProperty(object, path.shift());
				Reflect.setProperty(object, path[0], value);
			}
			catch(e:Dynamic) trace('stage $stageFile: ${prop.x.get("name")}: $e');
		}
		stageSprites.set(node.x.get('name'), spr);
	}

	public function beatHit(beat:Int)
	{
		for (object in added)
			if(Std.isOfType(object, CodenameSprite)) cast(object, CodenameSprite).beatHit(beat);
	}

	// ---------------- CHARACTERS ----------------
	public function getPose(char:String, position:String):CodenamePose
	{
		if(characterPoses.exists(char)) return characterPoses.get(char);
		return characterPoses.exists(position) ? characterPoses.get(position) : characterPoses.get('dad');
	}

	public function placeCharacter(char:Character, position:String, index:Int = 0)
	{
		var pose:CodenamePose = getPose(char.curCharacter, position);
		char.setPosition(pose.x + index * 20 + char.positionArray[0], pose.y + char.positionArray[1]);
		char.scrollFactor.set(pose.scrollX, pose.scrollY);
		if(pose.scaleX != 1 || pose.scaleY != 1) char.scale.set(char.jsonScale * pose.scaleX, char.jsonScale * pose.scaleY);
		char.angle = pose.angle;
	}

	// the names scripts of Codename use
	public function applyCharStuff(char:Character, position:String, ?index:Int = 0, ?_:Dynamic) placeCharacter(char, position, index);
	public function getCharPos(char:Character, position:String, ?_:Dynamic):CodenamePose return getPose(char.curCharacter, position);
	public function isCharFlipped(position:String, ?def:Bool = false):Bool return characterPoses.exists(position) ? characterPoses.get(position).flipX : def;
}

/**
 * FlxSprite with the helper functions of Codename
 */
@:keep
class CodenameSprite extends FlxSprite
{
	public var name:String;
	public var extra:Map<String, Dynamic> = [];
	public var animOffsets:Map<String, Array<Float>> = [];
	public var beatAnims:Array<String> = [];
	var curOffset:Array<Float> = [0, 0];
	public var beatInterval:Int = 2;
	public var beatOffset:Int = 0;
	public var zoomFactor:Float = 1; // 0 - the zoom of the camera does not change the sprite

	override public function draw()
	{
		var camera:FlxCamera = cameras[0];
		if(zoomFactor == 1 || camera == null || camera.zoom == 0)
		{
			super.draw();
			return;
		}
		var ratio:Float = FlxMath.lerp(1 / camera.zoom, 1, zoomFactor);
		var oldX:Float = x;
		var oldY:Float = y;
		var middleX:Float = x - camera.scroll.x * scrollFactor.x + width / 2;
		var middleY:Float = y - camera.scroll.y * scrollFactor.y + height / 2;
		x += (middleX - camera.width / 2) * (ratio - 1);
		y += (middleY - camera.height / 2) * (ratio - 1);
		scale.scale(ratio);
		super.draw();
		scale.scale(1 / ratio);
		x = oldX;
		y = oldY;
	}

	public function new(?x:Float = 0, ?y:Float = 0, ?image:Dynamic)
	{
		super(x, y);
		antialiasing = ClientPrefs.data.antialiasing;
		if(image != null) loadGraphic(image);
	}

	public function makeSolid(width:Float, height:Float, ?color:Int = 0xFFFFFFFF):CodenameSprite
	{
		makeGraphic(1, 1, color);
		antialiasing = false;
		scale.set(width, height);
		updateHitbox();
		return this;
	}

	public function addAnim(name:String, prefix:String, ?fps:Float = 24, ?loop:Bool = false, ?indices:Array<Int>, ?x:Float = 0, ?y:Float = 0)
	{
		if(indices != null && indices.length > 0) animation.addByIndices(name, prefix, indices, '', fps, loop);
		else animation.addByPrefix(name, prefix, fps, loop);
		animOffsets.set(name, [x, y]);
	}

	public function playAnim(name:String, ?force:Bool = false, ?_:Dynamic, ?reversed:Bool = false, ?frame:Int = 0)
	{
		if(animation.getByName(name) == null) return;
		animation.play(name, force, reversed == true, frame);
		var add:Array<Float> = animOffsets.exists(name) ? animOffsets.get(name) : [0, 0];
		offset.add(add[0] - curOffset[0], add[1] - curOffset[1]);
		curOffset = add;
	}

	public function hasAnimation(name:String):Bool return animation.getByName(name) != null;
	public function getAnimName():String return animation.curAnim != null ? animation.curAnim.name : null;
	public function isAnimFinished():Bool return animation.curAnim == null || animation.curAnim.finished;

	public function beatHit(beat:Int)
	{
		if(beatAnims.length < 1 || (beat + beatOffset) % beatInterval != 0) return;
		playAnim(beatAnims[Std.int(Math.abs((beat + beatOffset) / beatInterval)) % beatAnims.length], true);
	}
}

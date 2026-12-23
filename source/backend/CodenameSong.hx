package backend;

import flixel.FlxBasic;
import haxe.io.Path;
import openfl.Lib;
import openfl.filters.ShaderFilter;
import backend.CodenameMods.CodenameEvent;
import backend.CodenameStage.CodenameSprite;
import objects.Bar;
import objects.Character;
import objects.HealthIcon;
import objects.Note;
import objects.StrumNote;
import psychlua.LuaUtils;

#if HSCRIPT_ALLOWED
import crowplexus.hscript.Expr;
import crowplexus.hscript.Parser;
import crowplexus.hscript.Printer;
import crowplexus.hscript.Tools;
import psychlua.HScript.CustomInterp;
import psychlua.HScript.CustomFlxColor;
#end

/**
 * Easy Engine: a song of a Codename Engine mod while it is played: camera, events, scripts.
 * The song itself is still played by PlayState, this class only does what Psych charts cannot do.
 */
@:keep
@:access(states.PlayState)
class CodenameSong
{
	public var game:PlayState;
	public var data:Dynamic; // SONG.codename
	public var strumLines:CodenameStrumLines;
	public var stage:CodenameStage;
	public var events:Array<CodenameEvent>; // all of them
	public var eventsTween:Map<String, FlxTween> = [];
	public var curCameraTarget:Int = 0;
	public var cameraFocusOffset:FlxPoint = FlxPoint.get();
	public var camZoomingInterval:Float = 4;
	public var camZoomingStrength:Float = 1;
	public var camZoomingEvery:String = 'BEAT';
	public var camZoomingOffset:Float = 0;

	var curEvent:Int = 0;
	var usesOwnStage:Bool = false;

	// Codename has these in PlayState, scripts can touch them without breaking anything
	var healthBarBG:FlxSprite = new FlxSprite();
	var missesTxt:FlxText = new FlxText();
	var accuracyTxt:FlxText = new FlxText();

	public function new(game:PlayState)
	{
		this.game = game;
		data = PlayState.SONG.codename;
		events = data.events;
		strumLines = new CodenameStrumLines([for (i => line in (data.strumLines : Array<Dynamic>)) new CodenameStrumLine(this, line, i)]);
	}

	public function hasGirlfriend():Bool
	{
		for (line in strumLines.members) if(line.data.type == 2 && line.data.characters.length > 0) return true;
		return false;
	}

	// ---------------- START OF THE SONG ----------------
	public static function findStage(name:String):Bool
		return CodenameMods.getStageXml(name) != null;

	// gives false if the stage is not from the mod
	public function buildStage(name:String):Bool
	{
		var xml = CodenameMods.getStageXml(name);
		stage = new CodenameStage(name, xml);
		if(xml == null)
		{
			stage.defaultZoom = game.defaultCamZoom;
			for (pose in [{name: 'boyfriend', x: game.BF_X, y: game.BF_Y}, {name: 'dad', x: game.DAD_X, y: game.DAD_Y}, {name: 'girlfriend', x: game.GF_X, y: game.GF_Y}])
			{
				stage.characterPoses.get(pose.name).x = pose.x;
				stage.characterPoses.get(pose.name).y = pose.y;
			}
			return false;
		}
		usesOwnStage = true;
		stage.build(game);
		return true;
	}

	// characters are loaded, puts them where the stage wants
	public function setupCharacters()
	{
		for (line in strumLines.members)
		{
			var main:Character = getMain(line);
			for (i => name in (line.data.characters : Array<String>))
			{
				var char:Character = null;
				if(i == 0 && main != null) char = main;
				else
				{
					char = new Character(0, 0, name, line.data.type == 1);
					getGroup(line).add(char);
				}
				line.characters.push(char);
				stage.placeCharacter(char, line.data.position, i);
			}
		}

		for (event in events)
		{
			if(!isCharacterChange(event.name)) continue;
			var change = readCharacterChange(event.params);
			var line = strumLines.members[change.line];
			if(change.name == null || line == null) continue;
			prepareCharacter(line, change.name);
		}
	}

	function getMain(line:CodenameStrumLine):Character
	{
		for (other in strumLines.members)
		{
			if(other == line) break;
			if(other.data.type == line.data.type) return null; // only the first line of each type is a main character of Psych
		}
		return switch(line.data.type)
		{
			case 1: game.boyfriend;
			case 2: game.gf;
			default: game.dad;
		}
	}

	function getGroup(line:CodenameStrumLine):FlxSpriteGroup
	{
		return switch(line.data.type)
		{
			case 1: game.boyfriendGroup;
			case 2: game.gfGroup;
			default: game.dadGroup;
		}
	}

	// notes are loaded
	public function setupNotes()
	{
		var types:Map<String, String> = [];
		for (type in (data.noteTypes : Array<String>))
			if(type != null && Paths.fileExists('images/game/notes/$type.png', IMAGE)) types.set(type, 'game/notes/$type');

		var hidden:Array<Bool> = [for (type in [0, 1]) Lambda.exists(strumLines.members, function(line) return line.data.type == type && line.data.visible == false)];
		for (note in game.unspawnNotes)
		{
			if(types.exists(note.noteType)) note.texture = types.get(note.noteType);
			if(note.gfNote || hidden[note.mustPress ? 1 : 0]) note.multAlpha = 0;
		}
	}

	function setupStrums()
	{
		for (line in strumLines.members)
			if(line.data.visible == false && line.data.type != 2) line.visible = false;
	}

	// ---------------- PSYCH CALLBACKS ----------------
	// PlayState calls this with every callback it sends to scripts
	public function callback(name:String, args:Array<Dynamic>):Dynamic
	{
		var arg:Dynamic = args != null ? args[0] : null;
		switch(name)
		{
			case 'onUpdate':
				runEvents();
				for (tag in ['preUpdate', 'update']) call(tag, [arg]);
				if(!game.isCameraOnForcedPos) moveCamera();
			case 'onUpdatePost': call('postUpdate', [arg]);
			case 'onStepHit':
				call('stepHit', [game.curStep]);
				if(camZoomingEvery == 'STEP') bumpCamera(game.curStep);
			case 'onBeatHit':
				if(stage != null) stage.beatHit(game.curBeat);
				for (line in strumLines.members)
					for (i => char in line.characters)
						if((i > 0 || getMain(line) == null) && char != null && game.curBeat % char.danceEveryNumBeats == 0 && !char.getAnimationName().startsWith('sing') && !char.stunned) char.dance();
				call('beatHit', [game.curBeat]);
				if(camZoomingEvery == 'BEAT') bumpCamera(game.curBeat);
				if(game.curBeat % 4 == 0)
				{
					call('measureHit', [Std.int(game.curBeat / 4)]);
					if(camZoomingEvery == 'MEASURE') bumpCamera(Std.int(game.curBeat / 4));
				}
			case 'onCreatePost': for (tag in ['postCreate', 'createPost']) call(tag, []);
			case 'onStartCountdown':
				if(call('onStartCountdown', [makeEvent()], true)) game.skipCountdown = true; // the arrows are still needed
			case 'onCountdownStarted': setupStrums();
			case 'onSongStart': for (tag in ['onSongStart', 'onStartSong']) call(tag, []);
			case 'onEndSong': call('onSongEnd', []);
			case 'onPause': if(call('onGamePause', [makeEvent()], true)) return LuaUtils.Function_Stop;
			case 'onResume': call('onSubstateClose', [makeEvent()]);
			case 'onGameOver': if(call('onGameOver', [makeEvent()], true)) return LuaUtils.Function_Stop;
			case 'goodNoteHitPre', 'opponentNoteHitPre':
				var line = lineOf(arg);
				if(line != null && line.altSing) (arg : Note).animSuffix = '-alt';
			case 'goodNoteHit', 'opponentNoteHit':
				var note:Note = arg;
				var line = lineOf(note);
				var event:Dynamic = makeNoteEvent(note, line);
				call('onNoteHit', [event]);
				call(note.mustPress ? 'onPlayerHit' : 'onDadHit', [event]);
				if(line != null && !note.noAnimation)
					for (i in 1...line.characters.length)
					{
						line.characters[i].playAnim(game.singAnimations[note.noteData] + note.animSuffix, true);
						line.characters[i].holdTimer = 0;
					}
			case 'noteMiss': for (tag in ['onPlayerMiss', 'onNoteMiss']) call(tag, [makeNoteEvent(arg, lineOf(arg))]);
			case 'onSpawnNote': call('onNoteCreation', [makeNoteEvent(arg, lineOf(arg))]);
		}
		return LuaUtils.Function_Continue;
	}

	function lineOf(note:Note):CodenameStrumLine
	{
		if(note == null) return null;
		var type:Int = note.gfNote ? 2 : (note.mustPress ? 1 : 0);
		return Lambda.find(strumLines.members, function(line) return line.data.type == type);
	}

	public function destroy()
	{
		call('destroy', []);
		#if HSCRIPT_ALLOWED scripts = []; #end
		for (sprite in [healthBarBG, missesTxt, accuracyTxt]) sprite.destroy();
	}

	// ---------------- CAMERA ----------------
	public function getCameraPosition(char:Character, line:CodenameStrumLine):FlxPoint
	{
		var info:Dynamic = char.extraData.get('codename');
		var side:Float = line.data.type == 1 ? -100 : 150;
		if(info == null) // a character of Psych
		{
			var middle:FlxPoint = char.getMidpoint();
			middle.add(side + (line.data.type == 1 ? -char.cameraPosition[0] : char.cameraPosition[0]), char.cameraPosition[1] - 100);
			return middle;
		}
		var pose = stage.getPose(char.curCharacter, line.data.position);
		return FlxPoint.get(
			char.x - char.positionArray[0] + info.width / 2 + side + info.x + info.camx + pose.camxoffset,
			char.y - char.positionArray[1] + info.height / 2 - 100 + info.y + info.camy + pose.camyoffset
		);
	}

	public function moveCamera()
	{
		var line:CodenameStrumLine = strumLines.members[curCameraTarget];
		if(line == null) return;
		var x:Float = 0;
		var y:Float = 0;
		var amount:Int = 0;
		for (char in line.characters)
		{
			if(char == null) continue;
			var pos:FlxPoint = getCameraPosition(char, line);
			x += pos.x;
			y += pos.y;
			amount++;
			pos.put();
		}
		if(amount > 0) game.camFollow.setPosition(x / amount + cameraFocusOffset.x, y / amount + cameraFocusOffset.y);
	}

	public function startCamera()
	{
		moveCamera();
		if(stage != null && stage.startCam.x != null) game.camFollow.x = stage.startCam.x;
		if(stage != null && stage.startCam.y != null) game.camFollow.y = stage.startCam.y;
		FlxG.camera.snapToTarget();
	}

	function tweenCamera(tween:Dynamic, steps:Dynamic, ease:Dynamic, type:Dynamic)
	{
		if(tween == false)
		{
			FlxG.camera.snapToTarget();
			return;
		}
		if(ease == null || ease == 'CLASSIC') return;
		game.freezeCamera = true; // the usual camera movement would fight with the tween
		eventsTween.set('cameraMovement', FlxTween.tween(FlxG.camera.scroll, {x: game.camFollow.x - FlxG.camera.width / 2, y: game.camFollow.y - FlxG.camera.height / 2}, stepsToTime(steps, 4),
			{ease: getEase(ease, type), onComplete: function(_) game.freezeCamera = false}));
	}

	function bumpCamera(time:Int)
	{
		if(!game.camZooming || !ClientPrefs.data.camZooms || camZoomingInterval <= 0 || FlxG.camera.zoom >= game.defaultCamZoom + 0.35) return;
		if((time - camZoomingOffset) % camZoomingInterval != 0) return;
		FlxG.camera.zoom += 0.015 * camZoomingStrength * game.camZoomingMult;
		game.camHUD.zoom += 0.03 * camZoomingStrength * game.camZoomingMult;
	}

	// ---------------- EVENTS ----------------
	function runEvents()
	{
		while(curEvent < events.length && events[curEvent].time <= Conductor.songPosition)
		{
			var event:CodenameEvent = events[curEvent++];
			if(!game.generatedMusic) continue;
			try runEvent(event)
			catch(e:Dynamic) EasyMods.showError('${event.name}: $e');
		}
	}

	static function stepsToTime(steps:Dynamic, def:Float):Float
		return Math.max(0.001, Conductor.stepCrochet / 1000 * toFloat(steps, def) / PlayState.instance.playbackRate);

	static function toFloat(value:Dynamic, def:Float = 0):Float
	{
		if(value == null) return def;
		var number:Float = Std.isOfType(value, Float) ? value : Std.parseFloat(Std.string(value));
		return Math.isNaN(number) ? def : number;
	}

	static function getEase(name:Dynamic, type:Dynamic):Float->Float
	{
		if(name == null || name == 'linear') return FlxEase.linear;
		var ease:Dynamic = Reflect.field(FlxEase, '$name${type != null ? type : "In"}');
		return ease != null ? ease : FlxEase.linear;
	}

	function cancelTween(name:String)
	{
		var tween:FlxTween = eventsTween.get(name);
		if(tween != null) tween.cancel();
		eventsTween.remove(name);
		if(name == 'cameraMovement') game.freezeCamera = false;
	}

	public function runEvent(event:CodenameEvent)
	{
		var info:Dynamic = makeEvent();
		info.event = event;
		if(call('onEvent', [info], true)) return;

		var params:Array<Dynamic> = event.params;
		switch(event.name)
		{
			case 'Camera Movement':
				cancelTween('cameraMovement');
				game.isCameraOnForcedPos = false;
				curCameraTarget = Std.int(toFloat(params[0]));
				cameraFocusOffset.set(toFloat(params[5]), toFloat(params[6]));
				moveCamera();
				tweenCamera(params[1], params[2], params[3], params[4]);

			case 'Camera Position':
				cancelTween('cameraMovement');
				curCameraTarget = -1;
				if(params[6] == true) game.camFollow.setPosition(game.camFollow.x + toFloat(params[0]), game.camFollow.y + toFloat(params[1]));
				else game.camFollow.setPosition(toFloat(params[0]), toFloat(params[1]));
				tweenCamera(params[2], params[3], params[4], params[5]);

			case 'Add Camera Zoom':
				if(ClientPrefs.data.camZooms) getCamera(params[1]).zoom += toFloat(params[0], 0.05);

			case 'Camera Bop':
				if(ClientPrefs.data.camZooms)
				{
					FlxG.camera.zoom += toFloat(params[0]) * camZoomingStrength;
					game.camHUD.zoom += toFloat(params[0]) * camZoomingStrength;
				}

			case 'Camera Zoom':
				var isHUD:Bool = (params[2] == 'camHUD');
				var camera:FlxCamera = getCamera(params[2]);
				var tag:String = isHUD ? 'camHUD.zoom' : 'camGame.zoom';
				cancelTween(tag);

				var zoom:Float = toFloat(params[1], 1) * (params[6] == 'direct' ? 1 : stage.defaultZoom);
				if(params[7] == true) zoom *= camera.zoom;
				function setDefault(value:Float) if(isHUD) game.defaultHudZoom = value; else game.defaultCamZoom = value;

				if(params[0] == false)
				{
					camera.zoom = zoom;
					setDefault(zoom);
				}
				else if(params[4] == 'CLASSIC') setDefault(zoom);
				else eventsTween.set(tag, FlxTween.tween(camera, {zoom: zoom}, stepsToTime(params[3], 4), {ease: getEase(params[4], params[5]), onUpdate: function(_) setDefault(camera.zoom), onComplete: function(_) setDefault(zoom)}));

			case 'Camera Modulo Change':
				camZoomingInterval = toFloat(params[0], 4);
				camZoomingStrength = toFloat(params[1], 1);
				if(params[2] != null) camZoomingEvery = Std.string(params[2]).toUpperCase();
				camZoomingOffset = toFloat(params[3]);

			case 'Camera Flash':
				if(!ClientPrefs.data.flashing) return;
				var camera:FlxCamera = getCamera(params[3]);
				var color:FlxColor = CodenameMods.getColor(params[1]);
				if(params[0] == true) camera.fade(color, stepsToTime(params[2], 4), false, function() @:privateAccess camera._fxFadeAlpha = 0, true);
				else camera.flash(color, stepsToTime(params[2], 4), null, true);

			case 'Scroll Speed Change':
				if(game.songSpeedType == 'constant') return;
				cancelTween('scrollSpeed');
				var speed:Float = toFloat(params[1], 1);
				if(params[5] == true) speed *= game.songSpeed;
				else speed *= ClientPrefs.getGameplaySetting('scrollspeed');
				if(params[0] == false) game.songSpeed = speed;
				else eventsTween.set('scrollSpeed', FlxTween.tween(game, {songSpeed: speed}, stepsToTime(params[2], 4), {ease: getEase(params[3], params[4])}));

			case 'Alt Animation Toggle':
				var line = strumLines.members[Std.int(toFloat(params[2]))];
				if(line == null) return;
				line.altSing = (params[0] == true);
				for (char in line.characters)
				{
					char.idleSuffix = params[1] == true ? '-alt' : '';
					char.recalculateDanceIdle();
				}

			case 'Play Animation':
				var line = strumLines.members[Std.int(toFloat(params[0]))];
				if(line == null) return;
				for (char in line.characters)
				{
					if(!char.hasAnimation(params[1])) continue;
					char.playAnim(params[1], params[2] != false);
					char.specialAnim = true;
				}

			case 'HScript Call':
				call(Std.string(params[0]), params[1] != null ? Std.string(params[1]).split(',') : []);

			case 'Change Stage': changeStage(Std.string(params[0]));

			case 'Set Default Zoom':
				var zoom:Float = toFloat(params[0], 1) * (params[2] == 'direct' ? 1 : stage.defaultZoom);
				if(params[3] == true) zoom *= getCamera(params[1]).zoom;
				if(params[1] == 'camHUD') game.defaultHudZoom = zoom;
				else game.defaultCamZoom = zoom;

			default:
				if(isCharacterChange(event.name))
				{
					var change = readCharacterChange(params);
					if(change.name != null) changeCharacter(change.line, change.index, change.name, change.x, change.y);
				}
		}
	}

	function getCamera(name:Dynamic):FlxCamera
		return name == 'camHUD' ? game.camHUD : game.camGame;

	// ---------------- CHANGING CHARACTERS AND STAGES ----------------
	// events that are done by the engine, scripts of the mod with these names are not needed
	static function isOwnEvent(name:String):Bool
		return isCharacterChange(name) || name == 'Change Stage' || name == 'Set Default Zoom';

	static function isCharacterChange(name:String):Bool
		return name == 'Character Change' || name == 'Change Character' || name == 'New Change Character';

	// every mod has its own order of values here: (strumline, name, index), (strumline, index, name), (precache, strumline, index, name, x, y)
	static function readCharacterChange(params:Array<Dynamic>):{line:Int, index:Int, name:String, x:Float, y:Float}
	{
		var numbers:Array<Float> = [];
		var name:String = null;
		for (param in params)
		{
			if(param == null || Std.isOfType(param, Bool)) continue;
			var text:String = Std.string(param).trim();
			if(~/^-?[0-9]+(\.[0-9]+)?$/.match(text)) numbers.push(Std.parseFloat(text));
			else if(name == null) name = text;
		}
		return {line: Std.int(toFloat(numbers[0])), index: Std.int(toFloat(numbers[1])), name: name, x: toFloat(numbers[2]), y: toFloat(numbers[3])};
	}

	function prepareCharacter(line:CodenameStrumLine, name:String):Character
	{
		if(line.loaded.exists(name)) return line.loaded.get(name);
		for (char in line.characters) if(char != null && char.curCharacter == name)
		{
			line.loaded.set(name, char);
			return char;
		}
		var char:Character = new Character(0, 0, name, line.data.type == 1);
		getGroup(line).add(char);
		char.alpha = 0.00001;
		line.loaded.set(name, char);
		return char;
	}

	public function changeCharacter(lineIndex:Int, index:Int, name:String, x:Float = 0, y:Float = 0)
	{
		var line:CodenameStrumLine = strumLines.members[lineIndex];
		if(line == null) return;
		var old:Character = line.characters[index];
		if(old == null || old.curCharacter == name) return;

		line.loaded.set(old.curCharacter, old);
		var isMain:Bool = (getMain(line) == old);
		var char:Character = prepareCharacter(line, name);
		stage.placeCharacter(char, line.data.position, index);
		char.x += x;
		char.y += y;
		char.alpha = 1;
		char.visible = true;
		old.alpha = 0.00001;
		char.idleSuffix = old.idleSuffix;
		char.recalculateDanceIdle();
		char.dance();
		line.characters[index] = char;
		if(!isMain) return;

		switch(line.data.type)
		{
			case 1:
				game.boyfriend = char;
				game.iconP1.changeIcon(char.healthIcon);
			case 2: game.gf = char;
			default:
				game.dad = char;
				game.iconP2.changeIcon(char.healthIcon);
		}
		game.reloadHealthBarColors();
	}

	public function changeStage(name:String)
	{
		if(name == stage.stageFile) return;
		var xml = CodenameMods.getStageXml(name);
		if(xml == null || !usesOwnStage) return; // stages of Psych cannot be taken away in the middle of a song

		var position:Int = stage.takeOut(game);
		stage = new CodenameStage(name, xml);
		stage.build(game, position);
		game.defaultCamZoom = stage.defaultZoom;
		for (line in strumLines.members)
			for (i => char in line.characters) stage.placeCharacter(char, line.data.position, i);
		#if HSCRIPT_ALLOWED loadScripts('data/stages', name); #end
	}

	// ---------------- SCRIPTS ----------------
	static function makeEvent():Dynamic
	{
		var event:Dynamic = {cancelled: false};
		event.cancel = function(?_:Dynamic) event.cancelled = true;
		for (name in ['preventDefault', 'preventAnim', 'preventStrumGlow', 'preventVocalsUnmute', 'preventCamZooming', 'preventDeletion', 'preventStunned', 'preventMissSound', 'preventResetCombo', 'preventVocalsMute'])
			Reflect.setField(event, name, function() {});
		return event;
	}

	function makeNoteEvent(note:Note, line:CodenameStrumLine):Dynamic
	{
		var event:Dynamic = makeEvent();
		event.note = note;
		event.direction = note != null ? note.noteData : 0;
		event.strumID = event.direction;
		event.noteType = note != null ? note.noteType : null;
		event.player = note != null && note.mustPress;
		event.strumLine = line;
		event.characters = line != null ? line.characters : [];
		event.character = event.characters[0];
		event.healthGain = 0.023;
		return event;
	}

	#if HSCRIPT_ALLOWED
	static final extensions:Array<String> = ['hx', 'hscript', 'hsc', 'hxs', 'pack'];
	var scripts:Array<CodenameScript> = [];
	#end

	public function startScripts()
	{
		#if HSCRIPT_ALLOWED
		loadScripts('data/stages', stage.stageFile);
		loadScripts('songs/${data.folder}/scripts');
		loadScripts('songs/${data.folder}/scripts/${data.difficulty}');
		loadScripts('data/charts');
		loadScripts('songs');

		var names:Array<String> = [];
		for (event in events) if(!names.contains(event.name) && !isOwnEvent(event.name)) names.push(event.name);
		for (name in names) loadScripts('data/events', name);
		for (type in (data.noteTypes : Array<String>)) if(type != null) loadScripts('data/notes', type);
		call('create', []);
		#end
	}

	#if HSCRIPT_ALLOWED
	// all scripts of a folder, or only the ones with this name
	function loadScripts(folder:String, ?name:String)
	{
		var root:String = Paths.mods('${data.mod}/$folder/');
		var files:Array<String> = CodenameMods.readFolder(root);
		var found:Array<String> = [];
		for (ext in extensions)
			for (file in files)
			{
				if(Path.extension(file).toLowerCase() != ext) continue;
				var base:String = Path.withoutExtension(file).toLowerCase();
				if((name != null && base != name.toLowerCase()) || found.contains(base) || base.endsWith('.ui')) continue; // the same script can be there as .hx and as .pack
				if(folder.endsWith('events') == false && name == null && isOwnEvent(Path.withoutExtension(file))) continue;
				found.push(base);

				var code:String = File.getContent(root + file);
				if(ext == 'pack') code = code.split('________PACKSEP________')[1];
				if(code == null || code.trim().length < 1) continue;
				try scripts.push(new CodenameScript(this, root + file, code))
				catch(e:Error) { EasyMods.showError('$root$file: ${Printer.errorToString(e, false)}'); }
				catch(e:Dynamic) { EasyMods.showError('$root$file: $e'); }
			}
	}
	#end

	/**
	 * @return true if a script cancelled the event
	 */
	public function call(name:String, args:Array<Dynamic>, ?cancellable:Bool = false):Bool
	{
		#if HSCRIPT_ALLOWED
		for (script in scripts.copy()) script.call(name, args);
		#end
		return cancellable && args[0].cancelled == true;
	}

	// ---------------- WHAT SCRIPTS CAN SEE ----------------
	public static final fields:Array<String> = ['strumLines', 'stage', 'events', 'eventsTween', 'curCameraTarget', 'cameraFocusOffset', 'camZoomingInterval', 'camZoomingStrength',
		'healthBarBG', 'missesTxt', 'accuracyTxt', 'player', 'cpu', 'playerStrums', 'cpuStrums', 'bf', 'camera', 'inst', 'members', 'insert', 'SONG', 'downscroll', 'scrollSpeed', 'curBeatFloat', 'curStepFloat', 'startedSong',
		'moveCamera', 'accuracy', 'misses', 'changeCharacter', 'changeStage', 'getStrumlineCamPos'];

	public function getField(name:String):Dynamic
	{
		return switch(name)
		{
			case 'player', 'playerStrums': Lambda.find(strumLines.members, function(line) return line.data.type == 1);
			case 'cpu', 'cpuStrums': Lambda.find(strumLines.members, function(line) return line.data.type == 0);
			case 'bf': game.boyfriend;
			case 'camera': FlxG.camera;
			case 'inst': FlxG.sound.music;
			case 'members': new CodenameMembers(this);
			case 'insert': insert;
			case 'SONG': data;
			case 'downscroll': ClientPrefs.data.downScroll;
			case 'scrollSpeed': game.songSpeed;
			case 'curBeatFloat': game.curDecBeat;
			case 'curStepFloat': game.curDecStep;
			case 'startedSong': !game.startingSong;
			case 'accuracy': game.ratingPercent;
			case 'misses': game.songMisses;
			default: Reflect.getProperty(this, name);
		}
	}

	public function setField(name:String, value:Dynamic)
	{
		switch(name)
		{
			case 'scrollSpeed': game.songSpeed = value;
			case 'misses': game.songMisses = value;
			case 'player', 'cpu', 'playerStrums', 'cpuStrums', 'inst', 'members', 'insert', 'SONG', 'downscroll', 'bf', 'camera', 'stage', 'strumLines':
			default: Reflect.setProperty(this, name, value);
		}
	}

	function getStrumlineCamPos(index:Int, ?pos:FlxPoint, ?_:Dynamic):Dynamic
	{
		var line = strumLines.members[index];
		return {pos: getCameraPosition(line.characters[0], line), amount: line.characters.length};
	}

	// characters are inside groups in Psych, so a script gets the place of the group
	public function indexOf(object:Dynamic):Int
	{
		if(Std.isOfType(object, Character))
			for (group in [game.boyfriendGroup, game.dadGroup, game.gfGroup])
				if(group.members.indexOf(object) >= 0) return game.members.indexOf(group);
		if(object == game.healthBar || object == game.iconP1 || object == game.iconP2) return game.members.indexOf(game.uiGroup);
		return game.members.indexOf(object);
	}

	public function insert(position:Int, object:FlxBasic):FlxBasic
	{
		if(object == null) return null;
		return position < 0 ? game.add(object) : game.insert(Std.int(Math.min(position, game.members.length)), object);
	}
}

@:keep
class CodenameMembers
{
	var song:CodenameSong;
	public var length(get, never):Int;

	public function new(song:CodenameSong) this.song = song;
	function get_length():Int return song.game.members.length;
	public function indexOf(object:Dynamic):Int return song.indexOf(object);
	public function iterator():Iterator<FlxBasic> return song.game.members.iterator();
	public function contains(object:Dynamic):Bool return song.indexOf(object) >= 0;
}

@:keep
class CodenameList<T>
{
	public var members(get, never):Array<T>;
	public var length(get, never):Int;

	var list:Void->Array<T>;

	public function new(list:Void->Array<T>) this.list = list;
	function get_members():Array<T> return list();
	function get_length():Int return list().length;
	public function iterator():Iterator<T> return list().iterator();
	public function forEach(func:T->Void) for (item in list()) func(item);
	public function forEachAlive(func:T->Void) for (item in list()) func(item);
}

@:keep
class CodenameStrumLines
{
	public var members:Array<CodenameStrumLine>;
	public var length(get, never):Int;

	public function new(members:Array<CodenameStrumLine>) this.members = members;
	function get_length():Int return members.length;
	public function iterator():Iterator<CodenameStrumLine> return members.iterator();
	public function forEach(func:CodenameStrumLine->Void) for (line in members) func(line);
}

@:keep
class CodenameStrumLine
{
	public var data:Dynamic;
	public var ID:Int;
	public var characters:Array<Character> = [];
	public var loaded:Map<String, Character> = [];
	public var extra:Map<String, Dynamic> = [];
	public var altSing:Bool = false;
	public var notes:CodenameList<Note>;
	public var members(get, never):Array<StrumNote>;
	public var length(get, never):Int;
	public var cpu(get, set):Bool;
	public var visible(default, set):Bool = true;
	public var vocals(get, never):FlxSound;

	var song:CodenameSong;

	public function new(song:CodenameSong, data:Dynamic, id:Int)
	{
		this.song = song;
		this.data = data;
		ID = id;
		notes = new CodenameList<Note>(function():Array<Note>
		{
			var type:Int = this.data.type;
			var all:Array<Note> = [];
			for (list in [song.game.notes.members, song.game.unspawnNotes])
				for (note in list) if(note != null && note.exists && (type == 2 ? note.gfNote : (!note.gfNote && note.mustPress == (type == 1)))) all.push(note);
			return all;
		});
	}

	function get_members():Array<StrumNote>
	{
		return switch(data.type)
		{
			case 0: song.game.opponentStrums.members;
			case 1: song.game.playerStrums.members;
			default: [];
		}
	}
	function get_length():Int return members.length;
	function get_vocals():FlxSound return data.type == 1 ? song.game.vocals : song.game.opponentVocals;
	function get_cpu():Bool return data.type == 1 ? song.game.cpuControlled : true;
	function set_cpu(value:Bool):Bool
	{
		if(data.type == 1)
		{
			song.game.cpuControlled = value;
			if(song.game.botplayTxt != null) song.game.botplayTxt.visible = value;
		}
		return value;
	}

	function set_visible(value:Bool):Bool
	{
		visible = value;
		for (strum in members) strum.visible = value;
		for (note in notes.members) if(!note.gfNote) note.multAlpha = value ? (note.isSustainNote ? 0.6 : 1) : 0;
		return value;
	}

	public function iterator():Iterator<StrumNote> return members.iterator();
	public function forEach(func:StrumNote->Void) for (strum in members) func(strum);
}

#if HSCRIPT_ALLOWED
@:keep
class CodenameShader extends flixel.addons.display.FlxRuntimeShader
{
	public function new(?name:String = '', ?_:Dynamic)
	{
		var frag:String = null;
		var vert:String = null;
		if(name != null && name.length > 0)
		{
			var path:String = Paths.shaderFragment(name);
			if(FileSystem.exists(path)) frag = File.getContent(path);
			else throw 'no shader "$name"';
			path = Paths.shaderVertex(name);
			if(FileSystem.exists(path)) vert = File.getContent(path);
		}
		super(frag, vert);
	}
}

/**
 * One script of a Codename mod
 */
class CodenameScript
{
	public var path:String;

	var song:CodenameSong;
	var interp:CodenameInterp;
	var broken:Array<String> = [];

	public function new(song:CodenameSong, path:String, code:String)
	{
		this.song = song;
		this.path = path;

		interp = new CodenameInterp(song);
		for (name => value in getDefaults()) interp.variables.set(name, value);
		interp.variables.set('this', song.game);
		interp.variables.set('disableScript', function() interp = null);

		var parser:Parser = new Parser();
		parser.allowTypes = parser.allowJSON = parser.allowMetadata = true;
		interp.execute(parser.parseString(prepare(code), path));
	}

	// the small differences between the script languages of Codename and Psych
	function prepare(code:String):String
	{
		code = code.replace('\r', '');
		var lines:Array<String> = code.split('\n');
		var importLine:EReg = ~/^\s*(import|using)\s+([A-Za-z0-9_.]+)(\s+(as|in)\s+(\w+))?\s*;?/;
		var modifier:EReg = ~/^(\s*)(public|static|private|override|inline|dynamic)\s+(public|static|private|override|inline|dynamic|var|final|function)\b/;
		for (i in 0...lines.length)
		{
			if(importLine.match(lines[i]))
			{
				var name:String = importLine.matched(2);
				var short:String = importLine.matched(5) != null ? importLine.matched(5) : name.split('.').pop();
				if(!interp.variables.exists(short))
				{
					var value:Dynamic = Type.resolveClass(name);
					if(value == null) value = Type.resolveEnum(name);
					if(value != null) interp.variables.set(short, value);
				}
				lines[i] = importLine.matchedRight();
			}
			while(modifier.match(lines[i])) lines[i] = modifier.matched(1) + modifier.matched(3) + modifier.matchedRight();
		}
		code = lines.join('\n');
		return CodenameSyntax.convert(code);
	}

	public function call(name:String, args:Array<Dynamic>)
	{
		if(interp == null || !interp.variables.exists(name) || broken.contains(name)) return;
		var func:Dynamic = interp.variables.get(name);
		if(!Reflect.isFunction(func)) return;
		try Reflect.callMethod(null, func, args)
		catch(e:Error) { onError(name, Printer.errorToString(e, false)); }
		catch(e:Dynamic) { onError(name, Std.string(e)); }
	}

	var lastErrors:Array<String> = [];
	function onError(name:String, error:String)
	{
		interp.reset();
		trace('$path: $name: $error');
		if(name.toLowerCase().contains('update')) broken.push(name); // would fail on every frame
		if(lastErrors.contains(name)) return;
		lastErrors.push(name);
		EasyMods.showError('$path: $name: $error');
	}

	static var defaults:Map<String, Dynamic>;
	static function getDefaults():Map<String, Dynamic>
	{
		if(defaults != null)
		{
			refreshOptions();
			return defaults;
		}

		defaults = [
			'Std' => Std, 'Math' => Math, 'Reflect' => Reflect, 'Type' => Type, 'StringTools' => StringTools, 'Lambda' => Lambda, 'Date' => Date, 'DateTools' => DateTools, 'Json' => haxe.Json, 'Xml' => Xml,
			'StringMap' => haxe.ds.StringMap, 'IntMap' => haxe.ds.IntMap, 'FileSystem' => FileSystem,
			'FlxG' => FlxG, 'FlxBasic' => FlxBasic, 'FlxObject' => flixel.FlxObject, 'FlxCamera' => FlxCamera, 'HudCamera' => FlxCamera, 'FlxEase' => FlxEase, 'FlxTween' => FlxTween, 'FlxTimer' => FlxTimer,
			'FlxMath' => FlxMath, 'FlxSound' => FlxSound, 'FlxText' => FlxText, 'FunkinText' => FlxText, 'FlxGroup' => FlxTypedGroup, 'FlxTypedGroup' => FlxTypedGroup, 'FlxSpriteGroup' => FlxTypedSpriteGroup,
			'FlxPoint' => flixel.math.FlxPoint.FlxBasePoint, 'FlxColor' => CustomFlxColor, 'FlxBackdrop' => flixel.addons.display.FlxBackdrop, 'FlxGradient' => flixel.util.FlxGradient,
			'FlxFlicker' => flixel.effects.FlxFlicker, 'FlxTextBorderStyle' => FlxTextBorderStyle, 'BitmapData' => openfl.display.BitmapData, 'ColorTransform' => openfl.geom.ColorTransform, 'ShaderFilter' => ShaderFilter,
			'FlxSprite' => CodenameSprite, 'FunkinSprite' => CodenameSprite, 'CustomShader' => CodenameShader, 'FunkinShader' => CodenameShader,
			'PlayState' => PlayState, 'GameOverSubstate' => substates.GameOverSubstate, 'PauseSubState' => substates.PauseSubState, 'PauseSubstate' => substates.PauseSubState,
			'HealthIcon' => HealthIcon, 'Note' => Note, 'Strum' => StrumNote, 'Character' => Character, 'Boyfriend' => Character, 'Alphabet' => Alphabet, 'Paths' => Paths, 'Conductor' => Conductor, 'CoolUtil' => CoolUtil,
			'MainMenuState' => states.MainMenuState, 'FreeplayState' => states.FreeplayState, 'StoryMenuState' => states.StoryMenuState, 'TitleState' => states.TitleState
		];
		#if VIDEOS_ALLOWED
		defaults.set('FlxVideoSprite', hxvlc.flixel.FlxVideoSprite);
		defaults.set('FlxVideo', hxvlc.flixel.FlxVideo);
		#end

		defaults.set('FlxAxes', {X: flixel.util.FlxAxes.X, Y: flixel.util.FlxAxes.Y, XY: flixel.util.FlxAxes.XY, NONE: flixel.util.FlxAxes.NONE});
		defaults.set('FlxTextAlign', {LEFT: 'left', CENTER: 'center', RIGHT: 'right', JUSTIFY: 'justify'});
		var blends:Dynamic = {};
		for (name in ['add', 'multiply', 'screen', 'normal', 'subtract', 'overlay', 'lighten', 'darken', 'difference', 'invert', 'hardlight', 'alpha', 'erase', 'layer', 'shader'])
			Reflect.setField(blends, name.toUpperCase(), LuaUtils.blendModeFromString(name));
		defaults.set('BlendMode', blends);
		defaults.set('Options', {});
		defaults.set('Flags', {});
		defaults.set('engine', {name: 'Codename Engine', build: 2675, commit: 0, hash: ''});
		defaults.set('Framerate', {debugMode: 0, offset: {x: 0, y: 0}});
		defaults.set('WindowUtils', {winTitle: '', prefix: '', suffix: '', resetTitle: function() {}});
		defaults.set('window', Lib.application.window);
		defaults.set('Assets', {
			getPath: function(path:String) return path,
			exists: function(path:Dynamic, ?_:Dynamic) return Std.isOfType(path, String) ? FileSystem.exists(path) : path != null,
			getText: function(path:String) return FileSystem.exists(path) ? File.getContent(path) : null,
			getBytes: function(path:String) return FileSystem.exists(path) ? File.getBytes(path) : null
		});
		defaults.set('lerp', function(from:Float, to:Float, ratio:Float) return FlxMath.lerp(from, to, FlxMath.bound(ratio * 60 * FlxG.elapsed, 0, 1)));
		defaults.set('importScript', function(_:Dynamic) {});
		refreshOptions();
		return defaults;
	}

	static function refreshOptions()
	{
		var options:Dynamic = defaults.get('Options');
		options.colorHealthBar = true;
		options.antialiasing = ClientPrefs.data.antialiasing;
		options.downscroll = ClientPrefs.data.downScroll;
		options.ghostTapping = ClientPrefs.data.ghostTapping;
		options.flashingMenu = ClientPrefs.data.flashing;
		options.camZoomOnBeat = ClientPrefs.data.camZooms;
		options.gameplayShaders = ClientPrefs.data.shaders;
		options.lowMemoryMode = ClientPrefs.data.lowQuality;
		options.centeredFields = ClientPrefs.data.middleScroll;
		options.splashesEnabled = ClientPrefs.data.splashAlpha > 0;
		options.songOffset = ClientPrefs.data.noteOffset;
	}
}

/**
 * Shows PlayState to the script the way Codename does
 */
class CodenameInterp extends CustomInterp
{
	static inline var PAIR:String = CodenameSyntax.PAIR;

	var song:CodenameSong;

	public function new(song:CodenameSong)
	{
		super();
		this.song = song;
		parentInstance = song.game;
	}

	// after an error the interpreter must forget where it was
	public function reset()
	{
		depth = 0;
		inTry = false;
		if(topLocals != null) locals = topLocals;
	}

	var topLocals:Dynamic;
	override public function execute(expr:Expr):Dynamic
	{
		var result:Dynamic = super.execute(expr);
		topLocals = locals;
		return result;
	}

	function isOutside(id:String):Bool // not a variable of the script
		return !locals.exists(id) && !variables.exists(id) && (CodenameSong.fields.contains(id) || _instanceFields.contains(id));

	function setOutside(id:String, value:Dynamic):Dynamic
	{
		if(CodenameSong.fields.contains(id)) song.setField(id, value);
		else Reflect.setProperty(song.game, id, value);
		return value;
	}

	override function resolve(id:String):Dynamic
	{
		if(!locals.exists(id) && !variables.exists(id) && CodenameSong.fields.contains(id)) return song.getField(id);
		return super.resolve(id);
	}

	override function assign(e1:Expr, e2:Expr):Dynamic
	{
		switch(Tools.expr(e1))
		{
			case EIdent(id) if(isOutside(id)): return setOutside(id, expr(e2));
			default:
		}
		return super.assign(e1, e2);
	}

	override function evalAssignOp(op, fop, e1, e2):Dynamic
	{
		switch(Tools.expr(e1))
		{
			case EIdent(id) if(isOutside(id)): return setOutside(id, fop(resolve(id), expr(e2)));
			default:
		}
		return super.evalAssignOp(op, fop, e1, e2);
	}

	override function increment(e:Expr, prefix:Bool, delta:Int):Dynamic
	{
		switch(Tools.expr(e))
		{
			case EIdent(id) if(isOutside(id)):
				var value:Dynamic = resolve(id);
				setOutside(id, value + delta);
				return prefix ? value + delta : value;
			default:
		}
		return super.increment(e, prefix, delta);
	}

	// for (key => value in list), see CodenameScript.prepare
	override function forLoop(n:String, it:Expr, e:Expr)
	{
		var names:Array<String> = n.split(PAIR);
		if(names.length < 2)
		{
			super.forLoop(n, it, e);
			return;
		}

		var list:Dynamic = expr(it);
		var pairs:Array<Array<Dynamic>> = [];
		if(Std.isOfType(list, haxe.Constraints.IMap))
		{
			var map:haxe.Constraints.IMap<Dynamic, Dynamic> = cast list;
			for (key in map.keys()) pairs.push([key, map.get(key)]);
		}
		else
		{
			var iterator:Iterator<Dynamic> = makeIterator(list);
			while(iterator.hasNext()) pairs.push([pairs.length, iterator.next()]);
		}

		var old:Int = declared.length;
		for (name in names) declared.push({n: name, old: locals.get(name)});
		var i:Int = 0;
		var walker:Dynamic = {
			hasNext: function():Bool return i < pairs.length,
			next: function():Dynamic
			{
				for (k in 0...2) locals.set(names[k], {r: pairs[i][k], const: false});
				return pairs[i++];
			}
		};
		var walkerExpr:Expr = {e: EDirectValue(walker), pmin: it.pmin, pmax: it.pmax, origin: it.origin, line: it.line};
		super.forLoop(n, walkerExpr, e);
		restore(old);
	}

	override function get(o:Dynamic, f:String):Dynamic
	{
		if(o != null)
		{
			if(o == PlayState && f == 'SONG') return song.data;
			if(o == FlxG.scaleMode && (f == 'width' || f == 'height')) return f == 'width' ? FlxG.width : FlxG.height;
			if(o == song.game && CodenameSong.fields.contains(f)) return song.getField(f);
			if(Std.isOfType(o, Character))
			{
				var char:Character = cast o;
				switch(f)
				{
					case 'iconColor': return Std.int(FlxColor.fromRGB(char.healthColorArray[0], char.healthColorArray[1], char.healthColorArray[2]));
					case 'icon': return char.healthIcon;
					case 'extra': return char.extraData;
					case 'cameraOffset':
						var info:Dynamic = char.extraData.get('codename');
						return new CodenameOffset(info != null ? info : {});
				}
			}
		}
		return super.get(o, f);
	}

	override function set(o:Dynamic, f:String, v:Dynamic):Dynamic
	{
		if(o == song.game && CodenameSong.fields.contains(f))
		{
			song.setField(f, v);
			return v;
		}
		if(Std.isOfType(o, flixel.addons.display.FlxRuntimeShader)) // uniforms are fields in Codename
		{
			var shader:flixel.addons.display.FlxRuntimeShader = cast o;
			var uniform:Dynamic = Reflect.field(shader.data, f);
			if(uniform == null) return v;
			if(Std.isOfType(uniform, openfl.display.ShaderInput)) uniform.input = Std.isOfType(v, flixel.graphics.FlxGraphic) ? v.bitmap : v;
			else uniform.value = Std.isOfType(v, Array) ? v : [v];
			return v;
		}
		if(o == FlxG.scaleMode && (f == 'width' || f == 'height')) return v; // Codename can change the size of the game, we cannot
		if(Std.isOfType(o, Class))
		{
			try super.set(o, f, v)
			catch(e:Dynamic) trace('${Type.getClassName(o)}.$f does not exist here');
			return v;
		}
		return super.set(o, f, v);
	}

	override function fcall(o:Dynamic, f:String, args:Array<Dynamic>):Dynamic
	{
		if(o == null) return super.fcall(o, f, args);
		if(Std.isOfType(o, FlxCamera) || o == FlxG.game)
		{
			if(f == 'addShader' && args[0] != null)
			{
				addFilter(o, args[0]);
				return args[0];
			}
			if(f == 'removeShader')
			{
				removeFilter(o, args[0]);
				return null;
			}
		}
		else if(Std.isOfType(o, HealthIcon) && f == 'setIcon')
		{
			cast(o, HealthIcon).changeIcon(args[0]);
			return null;
		}
		else if(Std.isOfType(o, Character))
		{
			var char:Character = cast o;
			switch(f)
			{
				case 'getIcon': return char.healthIcon;
				case 'getAnimName': return char.getAnimationName();
				case 'isAnimFinished': return char.isAnimationFinished();
				case 'getCameraPosition':
					for (line in song.strumLines.members) if(line.characters.contains(char)) return song.getCameraPosition(char, line);
				case 'playAnim': // the third value is another thing in Codename
					char.playAnim(args[0], args[1] == true);
					return null;
			}
		}
		else if(Std.isOfType(o, Bar) && f == 'createFilledBar')
		{
			cast(o, Bar).setColors(args[0], args[1]);
			return null;
		}
		return super.fcall(o, f, args);
	}

	static function addFilter(o:Dynamic, shader:Dynamic)
	{
		if(!ClientPrefs.data.shaders) return;
		var filters:Array<openfl.filters.BitmapFilter> = getFilters(o);
		filters.push(new ShaderFilter(shader));
		o.setFilters(filters);
	}

	static function removeFilter(o:Dynamic, shader:Dynamic)
	{
		var filters:Array<openfl.filters.BitmapFilter> = [for (filter in getFilters(o)) if(!Std.isOfType(filter, ShaderFilter) || cast(filter, ShaderFilter).shader != shader) filter];
		o.setFilters(filters);
	}

	static function getFilters(o:Dynamic):Array<openfl.filters.BitmapFilter>
	{
		var filters:Array<openfl.filters.BitmapFilter> = Std.isOfType(o, FlxCamera) ? cast(o, FlxCamera).filters : @:privateAccess FlxG.game._filters;
		return filters != null ? filters.copy() : [];
	}
}

// char.cameraOffset.x += 10
@:keep
class CodenameOffset
{
	public var x(get, set):Float;
	public var y(get, set):Float;

	var info:Dynamic;

	public function new(info:Dynamic) this.info = info;
	function get_x():Float return info.camx != null ? info.camx : 0;
	function get_y():Float return info.camy != null ? info.camy : 0;
	function set_x(value:Float):Float return info.camx = value;
	function set_y(value:Float):Float return info.camy = value;
}
#end

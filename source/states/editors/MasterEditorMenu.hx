package states.editors;

import backend.WeekData;

import objects.Character;

import states.MainMenuState;
import states.FreeplayState;
import substates.ModSwitchSubState;

/**
 * Easy Engine: list of the editors, opened with 7 in the main menu
 */
class MasterEditorMenu extends MusicBeatState
{
	static inline var ROW_WIDTH:Int = 820;
	static inline var ROW_HEIGHT:Int = 64;
	static inline var LIST_Y:Int = 84;
	static inline var BAR_HEIGHT:Int = 84;

	// name for the code, key of the translation, name, what it does. Icons in easyEditors.png have the same order
	var options:Array<Array<String>> = [
		['Chart Editor', 'editor_chart', 'Chart Editor', 'Notes and events of a song'],
		['Character Editor', 'editor_character', 'Character Editor', 'Animations, size and camera'],
		['Stage Editor', 'editor_stage', 'Stage Editor', 'Background and places of the characters'],
		['Week Editor', 'editor_week', 'Week Editor', 'Songs of the Story Mode'],
		['Menu Character Editor', 'editor_menu_character', 'Menu Character Editor', 'Who stands in the Story Mode menu'],
		['Dialogue Editor', 'editor_dialogue', 'Dialogue Editor', 'What they say before a song'],
		['Dialogue Portrait Editor', 'editor_portrait', 'Dialogue Portrait Editor', 'Faces for the dialogues'],
		['Note Splash Editor', 'editor_splash', 'Note Splash Editor', 'Effect of a perfect hit']
	];
	var rows:Array<EditorRow> = [];
	var directories:Array<String> = [null];

	var curSelected:Int = 0;
	var curDirectory:Int = 0;
	var leaving:Bool = false;

	#if MODS_ALLOWED
	var modIcon:FlxSprite;
	var modName:FlxText;
	var modArrows:Array<FlxText> = [];
	#end

	override function create()
	{
		FlxG.camera.bgColor = FlxColor.BLACK;
		#if DISCORD_ALLOWED
		// Updating Discord Rich Presence
		DiscordClient.changePresence("Editors Main Menu", null);
		#end

		var bg:FlxSprite = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		bg.antialiasing = ClientPrefs.data.antialiasing;
		bg.scrollFactor.set();
		bg.color = 0xFF1C5A35;
		bg.screenCenter();
		add(bg);

		var title:FlxText = ModSwitchSubState.makeText(0, 22, FlxG.width, Language.getPhrase('editors_title', 'EDITORS'), 44);
		title.alignment = CENTER;
		title.color = 0xFF3DDC6B;
		add(title);

		for (i => option in options)
		{
			var row:EditorRow = new EditorRow(i, Language.getPhrase(option[1], option[2]), Language.getPhrase(option[1] + '_info', option[3]), ROW_WIDTH, ROW_HEIGHT - 6);
			row.setPosition((FlxG.width - ROW_WIDTH) / 2, LIST_Y + i * ROW_HEIGHT);
			row.scrollFactor.set();
			rows.push(row);
			add(row);
		}

		#if MODS_ALLOWED
		var bar:FlxSprite = new FlxSprite(0, FlxG.height - BAR_HEIGHT).makeGraphic(1, 1, 0xFF0E1F16);
		bar.scale.set(FlxG.width, BAR_HEIGHT);
		bar.updateHitbox();
		bar.alpha = 0.85;
		bar.scrollFactor.set();
		add(bar);

		var label:FlxText = ModSwitchSubState.makeText(0, bar.y + 8, FlxG.width, Language.getPhrase('editors_mod', 'WHERE TO SAVE AND LOAD'), 16);
		label.alignment = CENTER;
		label.color = 0xFF9BC9AA;
		add(label);

		modIcon = new FlxSprite();
		modIcon.scrollFactor.set();
		add(modIcon);
		modName = ModSwitchSubState.makeText(0, bar.y + 38, 0, '', 28);
		add(modName);
		for (text in ['<', '>'])
		{
			var arrow:FlxText = ModSwitchSubState.makeText(0, bar.y + 34, 0, text, 36);
			arrow.color = 0xFFC6FF4A;
			modArrows.push(arrow);
			add(arrow);
		}

		for (folder in Mods.getModDirectories()) directories.push(folder);
		var found:Int = directories.indexOf(Mods.currentModDirectory);
		if(found > -1) curDirectory = found;
		changeDirectory();
		#end
		changeSelection();

		FlxG.mouse.visible = true;
		super.create();
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);
		if(leaving) return;

		if(controls.UI_UP_P) changeSelection(-1);
		if(controls.UI_DOWN_P) changeSelection(1);
		if(FlxG.mouse.wheel != 0) changeSelection(FlxG.mouse.wheel > 0 ? -1 : 1);

		var clicked:Bool = false;
		if(FlxG.mouse.justMoved || FlxG.mouse.justPressed)
		{
			for (i => row in rows)
			{
				if(!FlxG.mouse.overlaps(row)) continue;
				if(i != curSelected) changeSelection(i - curSelected);
				clicked = FlxG.mouse.justPressed;
				break;
			}
		}

		#if MODS_ALLOWED
		if(controls.UI_LEFT_P) changeDirectory(-1);
		if(controls.UI_RIGHT_P) changeDirectory(1);
		if(FlxG.mouse.justPressed && FlxG.mouse.screenY >= FlxG.height - BAR_HEIGHT) changeDirectory(FlxG.mouse.screenX < FlxG.width / 2 ? -1 : 1);
		#end

		if(controls.BACK)
		{
			leaving = true;
			FlxG.mouse.visible = false;
			FlxG.sound.play(Paths.sound('cancelMenu'));
			MusicBeatState.switchState(new MainMenuState());
		}
		else if(controls.ACCEPT || clicked) openEditor(options[curSelected][0]);
	}

	function openEditor(name:String)
	{
		leaving = true;
		FlxG.mouse.visible = false;
		switch(name)
		{
			case 'Chart Editor'://felt it would be cool maybe
				LoadingState.loadAndSwitchState(new ChartingState(), false);
			case 'Character Editor':
				LoadingState.loadAndSwitchState(new CharacterEditorState(Character.DEFAULT_CHARACTER, false));
			case 'Stage Editor':
				LoadingState.loadAndSwitchState(new StageEditorState());
			case 'Week Editor':
				MusicBeatState.switchState(new WeekEditorState());
			case 'Menu Character Editor':
				MusicBeatState.switchState(new MenuCharacterEditorState());
			case 'Dialogue Editor':
				LoadingState.loadAndSwitchState(new DialogueEditorState(), false);
			case 'Dialogue Portrait Editor':
				LoadingState.loadAndSwitchState(new DialogueCharacterEditorState(), false);
			case 'Note Splash Editor':
				MusicBeatState.switchState(new NoteSplashEditorState());
		}
		if(FlxG.sound.music != null) FlxG.sound.music.volume = 0;
		FreeplayState.destroyFreeplayVocals();
	}

	function changeSelection(change:Int = 0)
	{
		FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		curSelected = FlxMath.wrap(curSelected + change, 0, options.length - 1);
		for (i => row in rows) row.setSelected(i == curSelected);
	}

	#if MODS_ALLOWED
	function changeDirectory(change:Int = 0)
	{
		if(change != 0) FlxG.sound.play(Paths.sound('scrollMenu'), 0.4);
		curDirectory = FlxMath.wrap(curDirectory + change, 0, directories.length - 1);

		WeekData.setDirectoryFromWeek();
		var folder:String = directories[curDirectory];
		var name:String = Language.getPhrase('editors_no_mod', 'No mod');
		if(folder == null || folder.length < 1) folder = '';
		else
		{
			Mods.currentModDirectory = folder;
			var pack:Dynamic = Mods.getPack(folder);
			name = (pack != null && pack.name != null) ? Std.string(pack.name) : folder;
		}

		modName.text = name;
		while(modName.width > 640 && name.length > 1)
		{
			name = name.substr(0, name.length - 1);
			modName.text = name.trim() + '...';
		}
		ModRow.loadModIcon(modIcon, folder);
		modIcon.setGraphicSize(44, 44);
		modIcon.updateHitbox();

		var full:Float = 44 + 14 + modName.width;
		modIcon.setPosition((FlxG.width - full) / 2, FlxG.height - 52);
		modName.x = modIcon.x + 58;
		modArrows[0].x = modIcon.x - 50;
		modArrows[1].x = modName.x + modName.width + 28;
	}
	#end
}

class EditorRow extends FlxSpriteGroup
{
	var back:FlxSprite;
	var line:FlxSprite;
	var others:Array<FlxSprite> = [];

	public function new(index:Int, name:String, info:String, rowWidth:Int, rowHeight:Int)
	{
		super();
		back = new FlxSprite();
		add(back);
		line = new FlxSprite().makeGraphic(1, 1, 0xFFC6FF4A);
		line.scale.set(8, rowHeight);
		line.updateHitbox();
		add(line);
		drawBack(false, rowWidth, rowHeight);

		var icon:FlxSprite = new FlxSprite().loadGraphic(Paths.image('easyEditors'), true, 96, 96);
		icon.animation.add('icon', [index], 0, false);
		icon.animation.play('icon');
		icon.antialiasing = ClientPrefs.data.antialiasing;
		icon.setGraphicSize(46, 46);
		icon.updateHitbox();
		icon.setPosition(24, (rowHeight - 46) / 2);
		add(icon);

		var title:FlxText = ModSwitchSubState.makeText(88, 5, 0, name, 26);
		add(title);
		var text:FlxText = ModSwitchSubState.makeText(88, 35, 0, info, 16);
		text.color = 0xFF9BC9AA;
		add(text);
		others = [icon, title, text];
	}

	function drawBack(selected:Bool, rowWidth:Float, rowHeight:Float)
	{
		back.makeGraphic(1, 1, selected ? 0xFF1F6B3C : 0xFF163524);
		back.scale.set(rowWidth, rowHeight);
		back.updateHitbox();
		back.alpha = 0.92;
	}

	public function setSelected(value:Bool)
	{
		drawBack(value, back.width, back.height);
		line.visible = value;
		for (sprite in others) sprite.alpha = value ? 1 : 0.75;
	}
}

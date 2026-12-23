package states;

import flixel.FlxState;

/**
 * Easy Engine: an empty menu that is completely run by a script of a mod, see backend.EasyMods
 */
class ModState extends MusicBeatState
{
	static var lastName:String = '';
	static var lastOriginal:Class<FlxState> = null;

	public var name:String;
	public var original:Class<FlxState>; // the menu this one is shown in place of, null for a new menu
	public var failed:Bool = false;

	public function new(?name:String, ?original:Class<FlxState>)
	{
		super();
		if(name == null) // a state reset creates it without arguments
		{
			name = lastName;
			original = lastOriginal;
		}
		this.name = lastName = name;
		this.original = lastOriginal = original;
	}

	override function create()
	{
		Paths.clearStoredMemory();
		Paths.clearUnusedMemory();
		#if MODS_ALLOWED Mods.pushGlobalMods(); #end
		Mods.loadTopMod();

		persistentUpdate = persistentDraw = true;
		FlxG.mouse.visible = false;
		TitleState.initialized = true;
		if(FlxG.sound.music == null)
		{
			FlxG.sound.playMusic(Paths.music('freakyMenu'), 0.7);
			Conductor.bpm = 102;
		}

		#if DISCORD_ALLOWED
		DiscordClient.changePresence("In the Menus", null);
		#end
		super.create();
	}

	var leaving:Bool = false;
	override function update(elapsed:Float)
	{
		if(name == 'MainMenuState' && subState == null && FlxG.keys.justPressed.TAB) // a mod with its own main menu must not be a trap
		{
			persistentUpdate = false;
			EasyMods.openModSwitch(this, function() persistentUpdate = true);
		}
		if(FlxG.sound.music != null) Conductor.songPosition = FlxG.sound.music.time;
		super.update(elapsed);

		if(failed && !leaving) // the script is broken: show the normal menu, never a black screen
		{
			leaving = true;
			if(original != null) MusicBeatState.switchState(Type.createInstance(original, []));
			else MusicBeatState.switchState(new MainMenuState());
		}
	}
}

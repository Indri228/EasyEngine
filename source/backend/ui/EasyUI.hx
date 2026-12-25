package backend.ui;

import flixel.FlxBasic;

/**
 * Easy Engine look of the Psych UI: bigger, green and translated.
 * Works only while `active` is true: every editor calls begin() first.
 */
class EasyUI
{
	public static var active:Bool = false;

	public static var SCALE:Float = 1.4;
	public static var TEXT_SIZE:Int = 14;
	public static var BOX_SIZE:Int = 22; // check boxes, radios, buttons of the steppers, height of the inputs
	public static var TAB_HEIGHT:Int = 28;

	public static inline var GREEN:FlxColor = 0xFF3DDC6B;
	public static inline var ACCENT:FlxColor = 0xFFC6FF4A;
	public static inline var DARK:FlxColor = 0xFF0E1F16;
	public static inline var LIGHT:FlxColor = 0xFFF2FFF5;
	public static inline var PANEL:FlxColor = 0xFF163524;
	public static inline var BUTTON:FlxColor = 0xFF1F6B3C;
	public static inline var BORDER:FlxColor = 0xFF2F8A52;
	public static inline var DANGER:FlxColor = 0xFFB23A48;

	/** Turns the look on until the next state */
	public static function begin(scale:Float = 1.3, textSize:Int = 13)
	{
		SCALE = scale;
		TEXT_SIZE = textSize;
		BOX_SIZE = textSize + 8;
		TAB_HEIGHT = textSize * 2;
		active = true;
		FlxG.signals.preStateCreate.addOnce(function(_) active = false);
	}

	/** Translation by the English text: spaces around and ":" at the end are kept */
	public static function tr(text:String, ?values:Array<Dynamic>):String
	{
		if(text == null) return text;

		var result:String = text;
		var body:String = text.trim();
		if(active && body.length > 0)
		{
			var before:String = text.substr(0, text.indexOf(body));
			var after:String = text.substr(before.length + body.length);
			if(body.endsWith(':'))
			{
				body = body.substr(0, body.length - 1);
				after = ':' + after;
			}
			result = before + Language.getPhrase('chart_' + body.replace('\n', ' '), body) + after;
		}
		if(values != null)
			for (num => value in values)
				result = result.replace('{${num + 1}}', Std.string(value));
		return result;
	}

	/** The whole text or, if there is no such phrase, every line of it */
	public static function trLines(text:String):String
	{
		var result:String = tr(text);
		if(result == text && text != null && text.contains('\n'))
			result = [for (line in text.split('\n')) tr(line)].join('\n');
		return result;
	}

	public static function font(text:FlxText, size:Int = 0)
	{
		text.font = Paths.font('vcr.ttf');
		text.size = size > 0 ? size : TEXT_SIZE;
	}

	/** One line that always fits */
	public static function fit(text:FlxText, width:Float, size:Int = 0)
	{
		if(size < 1) size = TEXT_SIZE;
		text.wordWrap = false;
		text.size = size;
		while(size > 9 && text.textField.textWidth > width - 6)
			text.size = --size;
	}

	/** Makes everything inside of a tab bigger, keeping the layout */
	public static function growGroup(group:FlxSpriteGroup)
	{
		for (member in group.members)
		{
			if(member == null) continue;
			var newX:Float = group.x + (member.x - group.x) * SCALE;
			var newY:Float = group.y + (member.y - group.y) * SCALE;
			grow(member);
			member.setPosition(newX, newY);
		}
	}

	/** Box with everything in it. The side that is closer to the edge of the screen stays in its place */
	public static function growBox(box:PsychUIBox)
	{
		var width:Float = box.bg.width;
		var height:Float = box.bg.height;
		var right:Bool = box.x + width / 2 > FlxG.width / 2;
		var bottom:Bool = box.y + height / 2 > FlxG.height / 2;
		for (tab in box.tabs) growGroup(tab.menu);
		box.grow(Std.int(width * SCALE), Std.int(height * SCALE));
		if(right) box.x -= box.bg.width - width;
		if(bottom) box.y -= box.bg.height - height;
		box.updateTabs();

		// Easy Engine: test key -uitour, shows all tabs one by one
		if(EasyMods.hasArg('-uitour') && box.tabs.length > 1)
			new flixel.util.FlxTimer().start(2, function(_) if(box.tabs != null) box.selectedIndex = (box.selectedIndex + 1) % box.tabs.length, 0);
	}

	/** Everything that stands right on the screen: texts get the font and the translation, buttons grow from their middle */
	public static function dress(members:Array<FlxBasic>, ?skip:Array<FlxBasic>, ?done:Array<FlxBasic>)
	{
		if(done == null) done = [];
		for (member in members)
		{
			if(member == null || done.contains(member) || (skip != null && skip.contains(member))) continue;
			done.push(member);

			if(Std.isOfType(member, PsychUIBox)) growBox(cast member);
			else if(Std.isOfType(member, FlxText)) dressText(cast member);
			else if(Std.isOfType(member, PsychUIButton))
			{
				var button:PsychUIButton = cast member;
				var middleX:Float = button.x + button.bg.width / 2;
				var middleY:Float = button.y + button.bg.height / 2;
				button.grow();
				button.setPosition(middleX - button.bg.width / 2, middleY - button.bg.height / 2);
			}
			else if(Std.isOfType(member, PsychUICheckBox) || Std.isOfType(member, PsychUIInputText) || Std.isOfType(member, PsychUIRadioGroup)) grow(cast member);
			else if(Std.isOfType(member, FlxTypedGroup) || Std.isOfType(member, FlxTypedSpriteGroup))
			{
				var inside:Array<FlxBasic> = []; //members of another type can not be cast to this array
				if(Std.isOfType(member, FlxTypedGroup)) (cast member:FlxTypedGroup<FlxBasic>).forEach(function(basic) inside.push(basic));
				else (cast member:FlxSpriteGroup).forEach(function(sprite) inside.push(sprite));
				dress(inside, skip, done);
			}
		}
	}

	static function dressText(text:FlxText)
	{
		var x:Float = text.x;
		var width:Float = text.width;
		text.font = Paths.font('vcr.ttf');
		text.text = trLines(text.text);
		if(text.alignment == CENTER && text.fieldWidth > 0 && text.fieldWidth < 1000) text.fieldWidth = Math.min(1000, text.fieldWidth * 1.6);

		if(text.alignment == CENTER) text.x = x + (width - text.width) / 2;
		else if(text.alignment == RIGHT) text.x = x + width - text.width;
	}

	/** The same for a dialog, from the middle of the screen */
	public static function growDialog(members:Array<FlxBasic>)
	{
		for (member in members)
		{
			if(member == null || !Std.isOfType(member, FlxSprite)) continue;
			var sprite:FlxSprite = cast member;
			var newX:Float = FlxG.width / 2 + (sprite.x - FlxG.width / 2) * SCALE;
			var newY:Float = FlxG.height / 2 + (sprite.y - FlxG.height / 2) * SCALE;
			grow(sprite);
			sprite.setPosition(newX, newY);
		}
	}

	static function grow(sprite:FlxSprite)
	{
		if(Std.isOfType(sprite, FlxText)) growText(cast sprite);
		else if(Std.isOfType(sprite, PsychUIButton)) cast(sprite, PsychUIButton).grow();
		else if(Std.isOfType(sprite, PsychUICheckBox)) cast(sprite, PsychUICheckBox).grow();
		else if(Std.isOfType(sprite, PsychUIInputText)) cast(sprite, PsychUIInputText).grow();
		else if(Std.isOfType(sprite, PsychUIRadioGroup)) cast(sprite, PsychUIRadioGroup).grow();
		else if(Std.isOfType(sprite, PsychUISlider)) cast(sprite, PsychUISlider).grow();
		else if(!Std.isOfType(sprite, FlxSpriteGroup))
		{
			sprite.setGraphicSize(sprite.width * SCALE, sprite.height * SCALE);
			sprite.updateHitbox();
		}
	}

	static function growText(text:FlxText)
	{
		var width:Float = text.fieldWidth;
		var big:Bool = text.size > 8;
		text.text = trLines(text.text);
		font(text, big ? 20 : TEXT_SIZE);
		text.color = big ? GREEN : LIGHT;
		text.fieldWidth = (big || width > 180) ? width * SCALE : 0; //small labels take as much place as they need
	}
}

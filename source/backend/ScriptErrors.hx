package backend;

typedef ScriptError = {
	var file:String;
	var line:Int; // 0 when it is not known
	var func:String;
	var message:String;
	var count:Int;
}

/**
 * Easy Engine: errors of the scripts with an explanation in simple words.
 * One short line is shown for every new error, F1 opens the window with all of them.
 */
class ScriptErrors
{
	public static var list:Array<ScriptError> = [];

	public static function add(file:String, line:Int, func:String, message:String)
	{
		file = file == null ? '?' : file.replace('\\', '/');
		message = message.trim();
		if(line < 1)
		{
			// "folder/file.lua:12: what is wrong"
			var place:EReg = ~/:(\d+):\s*/;
			if(place.match(message))
			{
				line = Std.parseInt(place.matched(1));
				message = place.matchedRight();
			}
		}

		for (error in list)
		{
			if(error.file != file || error.line != line || error.message != message) continue;
			error.count++;
			return;
		}
		if(list.length >= 50) list.shift();
		list.push({file: file, line: line, func: func, message: message, count: 1});
		Sys.println('ERROR ($func) $file:$line: $message');

		var name:String = file.split('/').pop();
		var text:String = line > 0 ? Language.getPhrase('script_error_line', 'Script error: {1}, line {2}.  F1 - details', [name, line])
			: Language.getPhrase('script_error', 'Script error: {1}.  F1 - details', [name]);
		if(list.length > 1) text = Language.getPhrase('script_errors', 'Script errors: {1}.  F1 - details', [list.length]);
		EasyMods.showError(text, 0xFF7A7A, true);
	}

	/** Lua gives the error as one text */
	public static function addLua(file:String, func:String, message:String)
		add(file, 0, func, message);

	public static function forget(file:String)
		list = [for (error in list) if(error.file != file) error];

	/** The line with the error and its neighbours, null when there is no such file */
	public static function getCode(error:ScriptError):Array<{line:Int, text:String}>
	{
		#if sys
		if(error.line < 1 || !FileSystem.exists(error.file)) return null;
		var lines:Array<String> = File.getContent(error.file).replace('\r', '').split('\n');
		return [for (i in error.line - 2...error.line + 1) if(i >= 0 && i < lines.length) {line: i + 1, text: lines[i].replace('\t', '  ')}];
		#else
		return null;
		#end
	}

	static function phrase(key:String, text:String, ?values:Array<Dynamic>):String
		return Language.getPhrase('error_$key', text, values);

	static function typeName(type:String):String
	{
		return switch(type)
		{
			case 'nil': phrase('type_nil', 'nothing (nil)');
			case 'string': phrase('type_string', 'a text');
			case 'number': phrase('type_number', 'a number');
			case 'boolean': phrase('type_boolean', 'true/false');
			case 'table': phrase('type_table', 'a table');
			case 'function': phrase('type_function', 'a function');
			default: type;
		}
	}

	public static function explain(message:String):String
	{
		var r:EReg = ~/attempt to call (?:a )?\w+ '(.+?)' \(a nil value\)/;
		if(r.match(message)) return phrase('call', 'There is no function "{1}". Check its name: big and small letters are different.', [r.matched(1)]);
		r = ~/attempt to call/;
		if(r.match(message)) return phrase('call_other', 'Something that is not a function is used like a function, with ( ).');
		r = ~/attempt to index \w+ '(.+?)' \(a (\w+) value\)/;
		if(r.match(message)) return phrase('index', '"{1}" is {2}, so nothing can be taken from it. Probably it was not created yet.', [r.matched(1), typeName(r.matched(2))]);
		r = ~/attempt to perform arithmetic on \w+ '(.+?)' \(a (\w+) value\)/;
		if(r.match(message)) return phrase('math', '"{1}" is not a number but {2}, it cannot be counted.', [r.matched(1), typeName(r.matched(2))]);
		r = ~/attempt to perform arithmetic on a (\w+) value/;
		if(r.match(message)) return phrase('math_other', 'Not a number but {1} is used in the counting.', [typeName(r.matched(1))]);
		r = ~/attempt to compare (?:two )?(\w+?)(?: values| with (\w+))/;
		if(r.match(message)) return phrase('compare', '{1} and {2} cannot be compared with < or >.', [typeName(r.matched(1)), typeName(r.matched(2) != null ? r.matched(2) : r.matched(1))]);
		r = ~/attempt to concatenate \w+ '(.+?)' \(a (\w+) value\)/;
		if(r.match(message)) return phrase('concat', '"{1}" is {2}, it cannot be joined to a text with .. - use tostring( ).', [r.matched(1), typeName(r.matched(2))]);
		r = ~/bad argument #(\d+) to '(.+?)' \((.+)\)/;
		if(r.match(message)) return phrase('argument', 'Wrong value number {1} in the function "{2}".', [r.matched(1), r.matched(2)]);
		r = ~/'(.+?)' expected \(to close '(.+?)' at line (\d+)\)/;
		if(r.match(message)) return phrase('close', '"{2}" from the line {3} is not closed: "{1}" is missing.', [r.matched(1), r.matched(2), r.matched(3)]);
		r = ~/'(.+?)' expected near '(.+?)'/;
		if(r.match(message)) return phrase('expected', '"{1}" is missing before "{2}".', [r.matched(1), r.matched(2)]);
		r = ~/unfinished string/;
		if(r.match(message)) return phrase('string', 'A quote of the text is not closed.');
		r = ~/unexpected symbol near '(.+?)'/;
		if(r.match(message)) return phrase('symbol', 'Something extra or wrong is written near "{1}".', [r.matched(1)]);
		r = ~/<eof>/;
		if(r.match(message)) return phrase('eof', 'The file ended too early, something is not closed.');

		r = ~/Unknown variable:? "?([\w.]+)/i;
		if(r.match(message)) return phrase('variable', 'There is no variable or function "{1}". Check its name.', [r.matched(1)]);
		r = ~/Unexpected token:? "?(.+?)"?$/i;
		if(r.match(message)) return phrase('token', 'Something extra or wrong is written near "{1}". Check the brackets and ; before it.', [r.matched(1)]);
		r = ~/Unterminated string/i;
		if(r.match(message)) return phrase('string', 'A quote of the text is not closed.');
		r = ~/Invalid access to field "?(\w+)/i;
		if(r.match(message)) return phrase('field', '"{1}" is taken from something that does not have it or does not exist.', [r.matched(1)]);
		r = ~/Null (Object Reference|Function Pointer)/i;
		if(r.match(message)) return phrase('null', 'The script uses something that does not exist (null).');
		return phrase('unknown', 'There is no simple explanation for this one, look at the text of the error below.');
	}

	public static function toText(error:ScriptError):String
	{
		var text:String = error.file + (error.line > 0 ? ':${error.line}' : '') + (error.func != null && error.func.length > 0 ? ' (${error.func})' : '') + '\n' + error.message + '\n' + explain(error.message);
		var code = getCode(error);
		if(code != null) for (line in code) text += '\n' + (line.line == error.line ? '> ' : '  ') + line.line + ': ' + line.text;
		return text;
	}

	/** Called by every menu and by the song */
	public static function checkKey(state:MusicBeatState)
	{
		if(list.length < 1 || !FlxG.keys.justPressed.F1 || state.subState != null) return;
		var game:PlayState = Std.isOfType(state, PlayState) ? cast state : null;
		if(game == null) state.openSubState(new substates.ScriptErrorsSubState());
		else game.openScriptErrors();
	}
}

package backend;

/**
 * Easy Engine: things that the script language of Codename understands and ours does not
 */
class CodenameSyntax
{
	public static inline var PAIR:String = '__PAIR__';

	public static function convert(code:String):String
	{
		code = ~/\bfor\s*\(\s*(\w+)\s*=>\s*(\w+)\s+in\b/g.replace(code, 'for ($1' + PAIR + '$2 in');
		code = ~/\bcatch\s*\(\s*(\w+)\s*\)/g.replace(code, 'catch($1:Dynamic)');
		code = ~/:\s*Map\s*<\s*Int\b[^=;\n]*=\s*\[\s*\]/g.replace(code, ' = new IntMap()');
		code = ~/:\s*Map\s*<[^=;\n]*=\s*\[\s*\]/g.replace(code, ' = new StringMap()');
		code = ~/\bnew\s+(\w+)\s*<[^()\n;]*>\s*\(/g.replace(code, 'new $1(');
		return defaultValues(code);
	}

	// function(a, b:Bool = true) {   ->   function(a, ?b:Bool) { if(b == null) b = true;
	static function defaultValues(code:String):String
	{
		var start:EReg = ~/\bfunction\b\s*\w*\s*\(/;
		var result:StringBuf = new StringBuf();
		while(start.match(code))
		{
			result.add(start.matchedLeft());
			result.add(start.matched(0));
			code = start.matchedRight();

			var parts:Array<String> = [''];
			var depth:Int = 0;
			var quote:String = null;
			var pos:Int = 0;
			while(pos < code.length)
			{
				var char:String = code.charAt(pos);
				if(quote != null) { if(char == quote) quote = null; }
				else if(char == '"' || char == "'") quote = char;
				else if(char == '(' || char == '[' || char == '{') depth++;
				else if(char == ')' && depth == 0) break;
				else if(char == ')' || char == ']' || char == '}') depth--;
				else if(char == ',' && depth == 0)
				{
					parts.push('');
					pos++;
					continue;
				}
				parts[parts.length - 1] += char;
				pos++;
			}

			var checks:String = '';
			var withValue:EReg = ~/^(\s*)\??(\w+)\s*(:[^=]*)?=([^=>][\s\S]*)$/;
			for (i => part in parts)
			{
				if(!withValue.match(part)) continue;
				var type:String = withValue.matched(3);
				parts[i] = withValue.matched(1) + '?' + withValue.matched(2) + (type != null ? type : '');
				checks += ' if(${withValue.matched(2)} == null) ${withValue.matched(2)} = ${withValue.matched(4).trim()};';
			}
			result.add(parts.join(','));
			code = code.substr(pos);

			var body:EReg = ~/^\)\s*(:\s*[\w.<>]+\s*)?\{/;
			if(checks.length > 0 && body.match(code))
			{
				result.add(body.matched(0) + checks);
				code = body.matchedRight();
			}
		}
		result.add(code);
		return result.toString();
	}
}
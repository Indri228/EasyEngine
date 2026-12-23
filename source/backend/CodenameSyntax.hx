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
		return code;
	}
}
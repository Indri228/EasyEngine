#if LUA_ALLOWED
package psychlua;

class CallbackHandler
{
	// Easy Engine: an object of the game inside of a list cannot be given to Lua and broke the function of the script, now it is nil there
	static function clean(value:Dynamic, depth:Int = 0):Dynamic
	{
		return switch(Type.typeof(value))
		{
			case TNull, TBool, TInt, TFloat, TClass(String), TClass(haxe.ds.StringMap), TClass(haxe.ds.ObjectMap): value;
			case TClass(Array) if(depth < 8): [for (item in (value : Array<Dynamic>)) clean(item, depth + 1)];
			case TObject if(depth < 8):
				var copy:Dynamic = {};
				for (name in Reflect.fields(value)) Reflect.setField(copy, name, clean(Reflect.field(value, name), depth + 1));
				copy;
			default: depth > 0 ? null : value;
		}
	}
	public static inline function call(l:State, fname:String):Int
	{
		try
		{
			//trace('calling $fname');
			var cbf:Dynamic = Lua_helper.callbacks.get(fname);

			//Local functions have the lowest priority
			//This is to prevent a "for" loop being called in every single operation,
			//so that it only loops on reserved/special functions
			if(cbf == null) 
			{
				//trace('checking last script');
				var last:FunkinLua = FunkinLua.lastCalledScript;
				if(last == null || last.lua != l)
				{
					//trace('looping thru scripts');
					for (script in PlayState.instance.luaArray)
						if(script != FunkinLua.lastCalledScript && script != null && script.lua == l)
						{
							//trace('found script');
							cbf = script.callbacks.get(fname);
							break;
						}
				}
				else cbf = last.callbacks.get(fname);
			}
			
			if(cbf == null) return 0;

			var nparams:Int = Lua.gettop(l);
			var args:Array<Dynamic> = [];

			for (i in 0...nparams) {
				args[i] = Convert.fromLua(l, i + 1);
			}

			var ret:Dynamic = null;
			/* return the number of results */

			ret = Reflect.callMethod(null,cbf,args);

			if(ret != null){
				Convert.toLua(l, clean(ret));
				return 1;
			}
		}
		catch(e:haxe.Exception)
		{
			if(Lua_helper.sendErrorsToLua)
			{
				LuaL.error(l, 'CALLBACK ERROR! ${e.details()}');
				return 0;
			}
			throw e;
		}
		return 0;
	}
}
#end
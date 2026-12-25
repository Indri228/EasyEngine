package backend;

import lime.app.Application;
import lime.system.Display;
import lime.system.System;

import flixel.util.FlxColor;

using StringTools;

#if (cpp && windows)
@:buildXml('
<target id="haxe">
	<lib name="dwmapi.lib" if="windows"/>
	<lib name="gdi32.lib" if="windows"/>
	<lib name="shell32.lib" if="windows"/>
</target>
')
@:cppFileCode('
#include <windows.h>
#include <dwmapi.h>
#include <winuser.h>
#include <wingdi.h>
#include <shellapi.h>
#include <string>

#define attributeDarkMode 20
#define attributeDarkModeFallback 19

#define attributeCaptionColor 34
#define attributeTextColor 35
#define attributeBorderColor 36

struct HandleData {
	DWORD pid = 0;
	HWND handle = 0;
};

BOOL CALLBACK findByPID(HWND handle, LPARAM lParam) {
	DWORD targetPID = ((HandleData*)lParam)->pid;
	DWORD curPID = 0;

	GetWindowThreadProcessId(handle, &curPID);
	if (targetPID != curPID || GetWindow(handle, GW_OWNER) != (HWND)0 || !IsWindowVisible(handle)) {
		return TRUE;
	}

	((HandleData*)lParam)->handle = handle;
	return FALSE;
}

HWND curHandle = 0;
void getHandle() {
	if (curHandle == (HWND)0) {
		HandleData data;
		data.pid = GetCurrentProcessId();
		EnumWindows(findByPID, (LPARAM)&data);
		curHandle = data.handle;
	}
}
')
#end
class Native
{
	public static function __init__():Void
	{
		#if (cpp && windows)
		// all files are opened from the folder of the game, also if it was started from another one
		untyped __cpp__('
			wchar_t gamePath[2048];
			DWORD gamePathSize = GetModuleFileNameW(NULL, gamePath, 2048);
			if (gamePathSize > 0 && gamePathSize < 2048) {
				wchar_t* lastSlash = wcsrchr(gamePath, 92);
				if (lastSlash) {
					*lastSlash = 0;
					SetCurrentDirectoryW(gamePath);
				}
			}
		');
		#end
		registerDPIAware();
	}

	public static function registerDPIAware():Void
	{
		#if (cpp && windows)
		// DPI Scaling fix for windows 
		// this shouldn't be needed for other systems
		// Credit to YoshiCrafter29 for finding this function
		untyped __cpp__('
			SetProcessDPIAware();	
			#ifdef DPI_AWARENESS_CONTEXT
			SetProcessDpiAwarenessContext(
				#ifdef DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2
				DPI_AWARENESS_CONTEXT_PER_MONITOR_AWARE_V2
				#else
				DPI_AWARENESS_CONTEXT_SYSTEM_AWARE
				#endif
			);
			#endif
		');
		#end
	}

	// Lime only keeps the first letter if there are letters that are not English
	public static function setWindowTitle(title:String):Void
	{
		Application.current.window.title = title;
		#if (cpp && windows)
		untyped __cpp__('
			getHandle();
			if (curHandle != (HWND)0) SetWindowTextW(curHandle, (const wchar_t*){0}.wchar_str());
		', title);
		#end
	}

	/** Moves a file or a folder to the recycle bin, the path must be full. Windows asks if it does not fit there */
	public static function moveToBin(path:String):Bool
	{
		#if (cpp && windows)
		path = path.replace('/', '\\');
		var result:Bool = false;
		untyped __cpp__('
			std::wstring from((const wchar_t*){0}.wchar_str());
			from.push_back(0);
			SHFILEOPSTRUCTW job;
			memset(&job, 0, sizeof(job));
			job.wFunc = FO_DELETE;
			job.pFrom = from.c_str();
			job.fFlags = FOF_ALLOWUNDO | FOF_NOCONFIRMATION | FOF_NOERRORUI | FOF_WANTNUKEWARNING;
			{1} = SHFileOperationW(&job) == 0 && !job.fAnyOperationsAborted;
		', path, result);
		return result;
		#else
		return false;
		#end
	}

	/** Languages of the computer like "ru-RU": first the one of Windows itself, then the one of the region (dates and numbers) */
	public static function getSystemLanguages():Array<String>
	{
		var test:String = EasyMods.getArg('-syslang'); // test key: -syslang pt-PT,en-US
		if(test != null) return test.split(',');

		#if (cpp && windows)
		var windows:String = '';
		var region:String = '';
		untyped __cpp__('
			char lang[16];
			char country[16];
			LCID ids[2] = { MAKELCID(GetUserDefaultUILanguage(), SORT_DEFAULT), GetUserDefaultLCID() };
			for (int i = 0; i < 2; i++) {
				if (!GetLocaleInfoA(ids[i], LOCALE_SISO639LANGNAME, lang, 16)) continue;
				if (!GetLocaleInfoA(ids[i], LOCALE_SISO3166CTRYNAME, country, 16)) country[0] = 0;
				::String name = ::String::create(lang) + HX_CSTRING("-") + ::String::create(country);
				if (i == 0) {0} = name; else {1} = name;
			}
		', windows, region);
		return [windows, region];
		#else
		return [openfl.system.Capabilities.language];
		#end
	}

	private static var fixedScaling:Bool = false;
	public static function fixScaling():Void
	{
		if (fixedScaling) return;
		fixedScaling = true;

		#if (cpp && windows)
		final display:Null<Display> = System.getDisplay(0);
		if (display != null)
		{
			final dpiScale:Float = display.dpi / 96;
			@:privateAccess Application.current.window.width = Std.int(Main.game.width * dpiScale);
			@:privateAccess Application.current.window.height = Std.int(Main.game.height * dpiScale);

			Application.current.window.x = Std.int((Application.current.window.display.bounds.width - Application.current.window.width) / 2);
			Application.current.window.y = Std.int((Application.current.window.display.bounds.height - Application.current.window.height) / 2);
		}

		untyped __cpp__('
			getHandle();
			if (curHandle != (HWND)0) {
				HDC curHDC = GetDC(curHandle);
				RECT curRect;
				GetClientRect(curHandle, &curRect);
				FillRect(curHDC, &curRect, (HBRUSH)GetStockObject(BLACK_BRUSH));
				ReleaseDC(curHandle, curHDC);
			}
		');
		#end
	}
}
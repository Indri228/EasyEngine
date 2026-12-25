package backend;

#if (MODS_ALLOWED && sys)
import haxe.io.Bytes;
import haxe.io.BytesBuffer;
import haxe.io.Path;
import haxe.zip.Uncompress;
import openfl.Lib;
import openfl.display.Sprite;
import openfl.events.Event;
import openfl.text.TextField;
import openfl.text.TextFormat;
import sys.io.FileInput;
import sys.io.FileOutput;
import sys.thread.Thread;

/**
 * Easy Engine: drop a zip or a folder with a mod on the window of the game and it is installed.
 * The work is done in another thread, so the game does not freeze.
 */
class ModInstaller
{
	// a folder that has one of these inside is a mod
	static final markers:Array<String> = ['characters', 'custom_events', 'custom_notetypes', 'data', 'songs', 'music', 'sounds', 'shaders', 'videos', 'images', 'stages', 'weeks', 'fonts', 'scripts', 'achievements'];
	// a mod does not need programs, they are never taken out of the archive
	static final programs:Array<String> = ['exe', 'dll', 'bat', 'cmd', 'com', 'scr', 'msi', 'ps1', 'vbs', 'lnk', 'ndll', 'pif', 'reg'];

	static inline var TEMP:String = 'mods_installing/';

	static var queue:Array<String> = [];
	static var busy:Bool = false;

	// written by the thread, read by the game
	static var progress:Float = 0;
	static var installed:Array<String> = [];
	static var error:String = null;
	static var finished:Bool = false;

	public static function init()
	{
		Lib.application.window.onDropFile.add(function(path:String) add(path));
		if(EasyMods.getArg('-install') != null) haxe.Timer.delay(function() add(EasyMods.getArg('-install')), 4000); // test key
	}

	public static function add(path:String)
	{
		if(path == null || !FileSystem.exists(path)) return;
		queue.push(path);
		if(!busy) next();
	}

	static function next()
	{
		if(queue.length < 1) return;
		var path:String = queue.shift();
		busy = true;
		progress = 0;
		installed = [];
		error = null;
		finished = false;

		var name:String = Path.withoutDirectory(Path.removeTrailingSlashes(path.replace('\\', '/')));
		show(Language.getPhrase('install_progress', 'Installing: {1}', [name]), false);
		Lib.current.stage.addEventListener(Event.ENTER_FRAME, onFrame);
		Thread.create(function()
		{
			try install(path, name)
			catch(e:InstallError) error = e.text
			catch(e:Dynamic)
			{
				trace('ModInstaller: $e');
				error = 'broken';
			}
			try deleteFolder(TEMP) catch(e:Dynamic) {}
			finished = true;
		});
	}

	// works even when the game is on auto pause
	static function onFrame(_)
	{
		if(!finished)
		{
			setProgress(progress);
			return;
		}

		Lib.current.stage.removeEventListener(Event.ENTER_FRAME, onFrame);
		busy = false;
		if(error == null)
		{
			Mods.updatedOnState = false;
			Mods.parseList();
			FlxG.sound.play(Paths.sound('confirmMenu'), 0.6);
			var names:String = [for (mod in installed) getModName(mod)].join(', ');
			show(ClientPrefs.data.allModsAtOnce ? Language.getPhrase('install_done_all', 'Mod installed: {1}', [names])
				: Language.getPhrase('install_done', 'Mod installed: {1}\nPress TAB in the main menu to choose it', [names]), true);
			Sys.println('TEST installed: ' + installed.join(', '));

			if(Std.isOfType(FlxG.state, states.ModsMenuState) && FlxG.state.subState == null)
				@:privateAccess cast(FlxG.state, states.ModsMenuState).reload();
		}
		else
		{
			FlxG.sound.play(Paths.sound('cancelMenu'), 0.6);
			show(switch(error)
			{
				case 'archive': Language.getPhrase('install_error_archive', 'This archive can not be opened.\nUnpack it and drop the folder of the mod here.');
				case 'file': Language.getPhrase('install_error_file', 'Drop a zip or a folder with a mod here.');
				case 'password': Language.getPhrase('install_error_password', 'This zip has a password.\nUnpack it and drop the folder of the mod here.');
				case 'nomod': Language.getPhrase('install_error_nomod', 'There is no mod for Psych or Codename Engine here.');
				case 'inside': Language.getPhrase('install_error_inside', 'This mod is already in the game.');
				default: Language.getPhrase('install_error_broken', 'Could not install: the file is damaged or there is no space.');
			}, true, 0xFF7A7A);
			Sys.println('TEST install error: $error');
		}
		next();
	}

	static function getModName(folder:String):String
	{
		var pack:Dynamic = Mods.getPack(folder);
		return pack != null && pack.name != null ? Std.string(pack.name) : folder;
	}

	// ---------------- INSTALLING ----------------
	static function install(path:String, name:String)
	{
		deleteFolder(TEMP);

		var source:ModSource;
		if(FileSystem.isDirectory(path))
		{
			var mods:String = Path.addTrailingSlash(FileSystem.fullPath(Paths.mods()).replace('\\', '/')).toLowerCase();
			var full:String = Path.addTrailingSlash(FileSystem.fullPath(path).replace('\\', '/')).toLowerCase();
			if(full.startsWith(mods) || mods.startsWith(full)) throw new InstallError('inside');
			source = new FolderSource(Path.addTrailingSlash(path));
		}
		else
		{
			switch(Path.extension(name).toLowerCase())
			{
				case 'zip': name = Path.withoutExtension(name);
				case 'rar', '7z', 'gz', 'tar', 'xz': throw new InstallError('archive');
				default: throw new InstallError('file');
			}
			source = new ZipSource(path);
		}

		try copyMods(source, name)
		catch(e:Dynamic)
		{
			source.close();
			throw e;
		}
		source.close();
	}

	static function copyMods(source:ModSource, name:String)
	{
		var files:Array<String> = source.files;
		var roots:Array<String> = findRoots(files);
		if(roots.length < 1) throw new InstallError('nomod');

		var total:Float = 0;
		var jobs:Array<{index:Int, root:Int, file:String}> = [];
		for (i => file in files)
		{
			if(file == null || programs.contains(Path.extension(file).toLowerCase())) continue;
			for (num => root in roots)
			{
				if(!file.startsWith(root)) continue;
				jobs.push({index: i, root: num, file: file.substr(root.length)});
				total += source.sizes[i];
				break;
			}
		}

		var done:Float = 0;
		for (job in jobs)
		{
			var target:String = TEMP + job.root + '/' + job.file;
			FileSystem.createDirectory(Path.directory(target));
			var output:FileOutput = File.write(target, true);
			try source.extract(job.index, output, function(bytes:Int)
			{
				done += bytes;
				progress = total > 0 ? done / total : 1;
			})
			catch(e:Dynamic)
			{
				output.close();
				throw e;
			}
			output.close();
		}

		// everything is unpacked, now it can be put to the other mods
		for (num => root in roots)
		{
			if(!FileSystem.exists(TEMP + num)) continue;
			var folder:String = getFolderName(root, name);
			FileSystem.rename(TEMP + num, Paths.mods(folder));
			installed.push(folder);
		}
	}

	/** Folders of the mods, '' or with "/" at the end */
	static function findRoots(files:Array<String>):Array<String>
	{
		var found:Array<String> = [];
		for (file in files)
		{
			if(file == null) continue;
			var parts:Array<String> = file.split('/');
			if(parts[0] == '__MACOSX') continue;

			for (i => part in parts)
			{
				var lower:String = part.toLowerCase();
				if(lower == 'assets' || lower == 'example_mods') break; // files of the engine itself
				var isMarker:Bool = i < parts.length - 1 ? markers.contains(lower) : (lower == 'pack.json' || lower == 'modpack.ini');
				if(!isMarker) continue;

				var root:String = [for (part in parts.slice(0, i)) part + '/'].join('');
				// empty folders of a clean engine have only "readme.txt" or "put your songs here.txt"
				if((root.toLowerCase().endsWith('mods/')) && parts[parts.length - 1].toLowerCase().endsWith('.txt')) break;
				if(!found.contains(root)) found.push(root);
				break;
			}
		}
		// a folder inside of another mod is a part of that mod
		return [for (root in found) if(Lambda.find(found, function(other) return other != root && root.startsWith(other)) == null) root];
	}

	static function getFolderName(root:String, archive:String):String
	{
		var name:String = root.length > 0 ? root.substr(0, root.length - 1).split('/').pop() : archive;
		if(['mods', 'mod', 'content', ''].contains(name.trim().toLowerCase())) name = archive;
		name = cleanName(name.replace('|', ' ')); // "|" is used in modsList.txt
		if(name.length < 1) name = 'New Mod';
		if(Mods.ignoreModFolders.contains(name.toLowerCase())) name += ' Mod';

		var result:String = name;
		var num:Int = 2;
		while(FileSystem.exists(Paths.mods(result))) result = name + ' ' + (num++);
		return result;
	}

	/** One part of a path without the symbols that Windows does not allow */
	public static function cleanName(name:String):String
	{
		name = ~/[<>:"|?*\x00-\x1f]/g.replace(name, '_').trim();
		while(name.endsWith('.')) name = name.substr(0, name.length - 1).trim();
		return name;
	}

	/** null for a path that wants to go out of the folder of the mod */
	public static function cleanPath(path:String):String
	{
		path = path.replace('\\', '/');
		if(path.endsWith('/')) return null; // a folder
		var parts:Array<String> = [];
		for (part in path.split('/'))
		{
			if(part.length < 1 || part == '.') continue;
			if(part.trim() == '..') return null;
			part = cleanName(part);
			if(part.length < 1) return null;
			parts.push(part);
		}
		return parts.length > 0 ? parts.join('/') : null;
	}

	static function deleteFolder(path:String)
	{
		path = Path.addTrailingSlash(path);
		if(!path.startsWith(TEMP) || !FileSystem.exists(path)) return;
		for (file in FileSystem.readDirectory(path))
		{
			if(FileSystem.isDirectory(path + file)) deleteFolder(path + file);
			else FileSystem.deleteFile(path + file);
		}
		FileSystem.deleteDirectory(Path.removeTrailingSlashes(path));
	}

	// ---------------- MESSAGE ----------------
	static var box:Sprite;
	static var label:TextField;
	static var hideTimer:haxe.Timer;
	static var boxWidth:Float = 0;

	static function show(text:String, hide:Bool, color:Int = 0xF2FFF5)
	{
		if(box == null)
		{
			box = new Sprite();
			box.mouseEnabled = box.mouseChildren = false;
			label = new TextField();
			label.defaultTextFormat = new TextFormat('_sans', 20, 0xFFFFFF, true, null, null, null, null, openfl.text.TextFormatAlign.CENTER);
			label.selectable = false;
			label.multiline = true;
			label.autoSize = openfl.text.TextFieldAutoSize.LEFT;
			label.x = 24;
			label.y = 16;
			box.addChild(label);
		}
		if(hideTimer != null) hideTimer.stop();

		label.textColor = color;
		label.text = text;
		boxWidth = Math.max(360, label.width + 48);
		label.x = (boxWidth - label.width) / 2;
		setProgress(hide ? -1 : 0);
		Lib.current.stage.addChild(box);
		if(hide) hideTimer = haxe.Timer.delay(function() if(!busy && box.parent != null) box.parent.removeChild(box), 6000);
	}

	static function setProgress(value:Float)
	{
		var height:Float = label.height + 32 + (value >= 0 ? 20 : 0);
		box.graphics.clear();
		box.graphics.lineStyle(3, 0x3DDC6B);
		box.graphics.beginFill(0x0E1F16, 0.95);
		box.graphics.drawRoundRect(0, 0, boxWidth, height, 18, 18);
		box.graphics.endFill();
		if(value >= 0)
		{
			box.graphics.lineStyle();
			box.graphics.beginFill(0x1F6B3C);
			box.graphics.drawRect(24, height - 28, boxWidth - 48, 10);
			box.graphics.beginFill(0xC6FF4A);
			box.graphics.drawRect(24, height - 28, (boxWidth - 48) * Math.min(1, value), 10);
			box.graphics.endFill();
		}
		box.x = (Lib.current.stage.stageWidth - boxWidth) / 2;
		box.y = 40;
	}
}

class InstallError
{
	public var text:String;
	public function new(text:String) this.text = text;
}

class ModSource
{
	public var files:Array<String> = []; // null is a file that must not be copied
	public var sizes:Array<Float> = [];

	public function extract(index:Int, output:FileOutput, onBytes:Int->Void) {}
	public function close() {}
}

class FolderSource extends ModSource
{
	var folder:String;
	var paths:Array<String> = [];

	public function new(folder:String)
	{
		this.folder = folder;
		// a mod dropped as "MyMod" is found as "MyMod/images", so its folder keeps the name
		var name:String = Path.withoutDirectory(Path.removeTrailingSlashes(folder.replace('\\', '/')));
		read('', name + '/');
	}

	function read(inside:String, prefix:String)
	{
		for (file in FileSystem.readDirectory(folder + inside))
		{
			if(FileSystem.isDirectory(folder + inside + file)) read(inside + file + '/', prefix);
			else
			{
				paths.push(folder + inside + file);
				files.push(ModInstaller.cleanPath(prefix + inside + file));
				sizes.push(FileSystem.stat(folder + inside + file).size);
			}
		}
	}

	override function extract(index:Int, output:FileOutput, onBytes:Int->Void)
	{
		var input:FileInput = File.read(paths[index], true);
		var buffer:Bytes = Bytes.alloc(1 << 20);
		try
		{
			while(true)
			{
				var count:Int = input.readBytes(buffer, 0, buffer.length);
				output.writeFullBytes(buffer, 0, count);
				onBytes(count);
			}
		}
		catch(e:haxe.io.Eof) {}
		catch(e:Dynamic)
		{
			input.close();
			throw e;
		}
		input.close();
	}
}

/** Reads one file of the archive at a time, a big mod does not fill the memory */
class ZipSource extends ModSource
{
	var input:FileInput;
	var entries:Array<{method:Int, packed:Int, size:Int, offset:Int, locked:Bool}> = [];

	public function new(path:String)
	{
		input = File.read(path, true);
		try readList()
		catch(e:Dynamic)
		{
			input.close();
			throw e;
		}
	}

	function readAt(offset:Int, length:Int):Bytes
	{
		input.seek(offset, SeekBegin);
		return input.read(length);
	}

	function readList()
	{
		input.seek(0, SeekEnd);
		var size:Int = input.tell();
		if(size < 22) throw new InstallError(size < 0 ? 'archive' : 'broken'); // over 2 GB

		// the list of files is at the end of the archive
		var tailSize:Int = Std.int(Math.min(size, 65557));
		var tail:Bytes = readAt(size - tailSize, tailSize);
		var end:Int = tailSize - 22;
		while(end >= 0 && tail.getInt32(end) != 0x06054b50) end--;
		if(end < 0) throw new InstallError('broken');

		var count:Int = tail.getUInt16(end + 10);
		var listSize:Int = tail.getInt32(end + 12);
		var listStart:Int = tail.getInt32(end + 16);
		if(count == 0xFFFF || listStart < 0 || listSize < 0) throw new InstallError('archive'); // zip64
		if(listStart + listSize > size) throw new InstallError('broken');

		var list:Bytes = readAt(listStart, listSize);
		var pos:Int = 0;
		for (i in 0...count)
		{
			if(list.getInt32(pos) != 0x02014b50) throw new InstallError('broken');
			var flags:Int = list.getUInt16(pos + 8);
			var nameSize:Int = list.getUInt16(pos + 28);
			entries.push({
				method: list.getUInt16(pos + 10),
				packed: list.getInt32(pos + 20),
				size: list.getInt32(pos + 24),
				offset: list.getInt32(pos + 42),
				locked: (flags & 1) != 0
			});
			files.push(ModInstaller.cleanPath(readName(list.sub(pos + 46, nameSize), (flags & 0x800) != 0)));
			sizes.push(list.getInt32(pos + 24));
			pos += 46 + nameSize + list.getUInt16(pos + 30) + list.getUInt16(pos + 32);
		}
	}

	// old archivers write Russian names in the code page of DOS
	static function readName(name:Bytes, isUTF:Bool):String
	{
		if(isUTF || looksLikeUTF(name)) return name.toString();
		var result:StringBuf = new StringBuf();
		for (i in 0...name.length)
		{
			var code:Int = name.get(i);
			if(code < 0x80) result.addChar(code);
			else if(code < 0xB0) result.addChar(0x410 + code - 0x80);
			else if(code >= 0xE0 && code < 0xF0) result.addChar(0x440 + code - 0xE0);
			else if(code == 0xF0) result.addChar(0x401);
			else if(code == 0xF1) result.addChar(0x451);
			else result.addChar('_'.code);
		}
		return result.toString();
	}

	static function looksLikeUTF(name:Bytes):Bool
	{
		var i:Int = 0;
		while(i < name.length)
		{
			var code:Int = name.get(i++);
			if(code < 0x80) continue;
			var more:Int = code >= 0xF0 ? 3 : (code >= 0xE0 ? 2 : (code >= 0xC2 ? 1 : -1));
			if(more < 0) return false;
			while(more-- > 0) if(i >= name.length || (name.get(i++) & 0xC0) != 0x80) return false;
		}
		return true;
	}

	override function extract(index:Int, output:FileOutput, onBytes:Int->Void)
	{
		var entry = entries[index];
		if(entry.locked) throw new InstallError('password');
		if(entry.method != 0 && entry.method != 8) throw new InstallError('archive');
		if(entry.size < 0 || entry.packed < 0) throw new InstallError('archive');
		if(entry.size == 0) return;

		var header:Bytes = readAt(entry.offset, 30);
		if(header.getInt32(0) != 0x04034b50) throw new InstallError('broken');
		var data:Bytes = readAt(entry.offset + 30 + header.getUInt16(26) + header.getUInt16(28), entry.packed);

		var written:Int = 0;
		if(entry.method == 0)
		{
			output.writeFullBytes(data, 0, data.length);
			onBytes(data.length);
			written = data.length;
		}
		else
		{
			var unpack:Uncompress = new Uncompress(-15); // without the zlib header
			var buffer:Bytes = Bytes.alloc(1 << 20);
			var pos:Int = 0;
			try
			{
				while(true)
				{
					var step = unpack.execute(data, pos, buffer, 0);
					pos += step.read;
					written += step.write;
					if(written > entry.size) throw new InstallError('broken');
					output.writeFullBytes(buffer, 0, step.write);
					onBytes(step.write);
					if(step.done) break;
					if(step.read == 0 && step.write == 0) throw new InstallError('broken');
				}
			}
			catch(e:Dynamic)
			{
				unpack.close();
				throw e;
			}
			unpack.close();
		}
		if(written != entry.size) throw new InstallError('broken');
	}

	override function close() input.close();
}
#end

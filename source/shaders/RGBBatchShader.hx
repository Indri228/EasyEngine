package shaders;

import flixel.system.FlxAssets.FlxShader;
import shaders.RGBPalette.RGBPaletteShader;

/**
 * Easy Engine: the arrows have different colors, so each of them was drawn on its own, which is slow.
 * This shader gets the colors with every arrow and not once for all, so neighbours are drawn together.
 * It looks the same as RGBPaletteShader, and scripts still use RGBPaletteShader as before:
 * the swap is made only for the moment of drawing (Note.drawComplex, StrumNote.drawComplex, FlxDrawQuadsItem).
 */
class RGBBatchShader extends FlxShader
{
	public static var shared(get, null):RGBBatchShader;
	static function get_shared():RGBBatchShader
	{
		if(shared == null) shared = new RGBBatchShader();
		return shared;
	}

	public static var enabled:Bool = !backend.EasyMods.hasArg('-nobatch'); // test key, to compare the look
	public static var current:RGBPaletteShader = null; // whose colors the next arrow has

	public static inline function canUse(shader:FlxShader):Bool
		return enabled && shader != null && Type.getClass(shader) == RGBPaletteShader;

	@:glVertexSource("
		#pragma header

		attribute float alpha;
		attribute vec4 colorMultiplier;
		attribute vec4 colorOffset;
		uniform bool hasColorTransform;

		attribute vec3 rgbRed;
		attribute vec3 rgbGreen;
		attribute vec3 rgbBlue;
		attribute float rgbMult;

		varying vec3 rgbRedv;
		varying vec3 rgbGreenv;
		varying vec3 rgbBluev;
		varying float rgbMultv;

		void main(void)
		{
			#pragma body

			openfl_Alphav = openfl_Alpha * alpha;

			if (hasColorTransform)
			{
				openfl_ColorOffsetv = colorOffset / 255.0;
				openfl_ColorMultiplierv = colorMultiplier;
			}

			rgbRedv = rgbRed;
			rgbGreenv = rgbGreen;
			rgbBluev = rgbBlue;
			rgbMultv = rgbMult;
		}")
	@:glFragmentSource("
		#pragma header

		varying vec3 rgbRedv;
		varying vec3 rgbGreenv;
		varying vec3 rgbBluev;
		varying float rgbMultv;

		void main(void)
		{
			vec4 color = flixel_texture2D(bitmap, openfl_TextureCoordv);
			if (color.a > 0.0)
			{
				vec3 changed = min(color.r * rgbRedv + color.g * rgbGreenv + color.b * rgbBluev, vec3(1.0));
				color.rgb = mix(color.rgb, changed, rgbMultv);
			}
			gl_FragColor = color;
		}")
	public function new()
	{
		super();
	}
}

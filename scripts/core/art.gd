class_name Art
extends RefCounted
# Shared soft textures, made once in code so there are no image files to manage.

static var _soft: Texture2D
static var _cloud: Texture2D
static var _disc: Texture2D


# A hard-edged disc for things drawn by the hundred, such as trees. Pictures that
# share a texture are sent to the graphics card in one go; circles are not.
static func disc() -> Texture2D:
	if _disc == null:
		var image := Image.create(64, 64, true, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 64:
				var away: float = Vector2(x - 31.5, y - 31.5).length()
				image.set_pixel(x, y, Color(1, 1, 1, clampf(31.0 - away, 0.0, 1.0)))
		image.generate_mipmaps()
		_disc = ImageTexture.create_from_image(image)
	return _disc


static func soft_circle() -> Texture2D:
	if _soft == null:
		_soft = _radial([0.0, 0.35, 1.0], [Color(1, 1, 1, 1), Color(1, 1, 1, 0.6), Color(1, 1, 1, 0)])
	return _soft


# Fuller middle, quicker edge: reads as a lump of cloud rather than a glow.
static func cloud_puff() -> Texture2D:
	if _cloud == null:
		_cloud = _radial([0.0, 0.5, 0.78, 1.0], [Color(1, 1, 1, 0.95), Color(1, 1, 1, 0.8), Color(1, 1, 1, 0.3), Color(1, 1, 1, 0)])
	return _cloud


static func _radial(offsets: Array, colors: Array) -> Texture2D:
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array(offsets)
	gradient.colors = PackedColorArray(colors)
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 128
	texture.height = 128
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture


# Colour of empty air at a height: warm haze low down, near-black blue at the top.
static func sky_color(altitude: float) -> Color:
	var stops: Array = [[0.0, Color("a9c6cf")], [9000.0, Color("8fb8cf")], [18000.0, Color("6397c2")],
		[32000.0, Color("35659e")], [48000.0, Color("1b3568")], [63000.0, Color("0a1230")]]
	for i in range(1, stops.size()):
		if altitude <= stops[i][0]:
			return stops[i - 1][1].lerp(stops[i][1], inverse_lerp(stops[i - 1][0], stops[i][0], maxf(altitude, 0.0)))
	return stops[-1][1]

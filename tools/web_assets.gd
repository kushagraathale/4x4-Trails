extends SceneTree
## Makes the light asset set used by the browser version. Run after changing anything in assets/car or assets/world:
##   godot --headless --path . -s res://tools/web_assets.gd
const OUT := "res://assets/web/"
var total := 0

func save(n: String, b: PackedByteArray) -> void:
	var f := FileAccess.open(OUT + n + ".dat", FileAccess.WRITE); f.store_buffer(b); f.close(); total += b.size(); print("%-14s %6.2f MB" % [n, b.size() / 1048576.0])

func picture(src: String, w: int, q: float) -> void:
	var i := Image.load_from_file(ProjectSettings.globalize_path("res://assets/" + src)); var h := roundi(float(w) * i.get_height() / i.get_width())
	if i.get_width() != w: i.resize(w, h, Image.INTERPOLATE_LANCZOS)
	save(src.get_file().get_basename(), i.save_webp_to_buffer(true, q))

func _init() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	picture("car/body_color.png", 2048, 0.90); picture("car/body_orm.png", 1024, 0.90); picture("car/wheel_color.png", 1024, 0.88); picture("car/wheel_orm.png", 512, 0.88)
	picture("world/detail.png", 1024, 0.88); picture("world/detail_n.png", 1024, 0.92); picture("world/far_color.png", 1400, 0.90); picture("world/far_normal.png", 1400, 0.94); picture("world/pine_cards.png", 1536, 0.88); picture("world/branch.png", 1024, 0.86)
	# the sky, scaled into 0-1 (World.SKY_RANGE puts the brightness back)
	var sky := Image.load_from_file(ProjectSettings.globalize_path("res://assets/world/sky.hdr")); sky.resize(2048, 1024, Image.INTERPOLATE_BILINEAR); sky.convert(Image.FORMAT_RGBF); var o := Image.create(2048, 1024, false, Image.FORMAT_RGB8); var top := 0.0; var over := 0
	for y in 1024:
		for x in 2048:
			var c := sky.get_pixel(x, y); var m := maxf(c.r, maxf(c.g, c.b)); top = maxf(top, m); over += int(m > World.SKY_RANGE); o.set_pixel(x, y, (c / World.SKY_RANGE).clamp().linear_to_srgb())
	print("sky brightest %.2f, %d of 2097152 pixels above the range" % [top, over]); save("sky", o.save_webp_to_buffer(true, 0.94))
	# heights to the nearest 1/128 m: squeezes well and needs no slow unpacking
	var h := FileAccess.get_file_as_bytes("res://assets/world/height.bin").to_float32_array()
	for i in h.size(): h[i] = roundf(h[i] * 128.0) / 128.0
	save("height", h.to_byte_array().compress(FileAccess.COMPRESSION_ZSTD))
	save("mask", Image.create_from_data(2049, 2049, false, Image.FORMAT_RGBA8, FileAccess.get_file_as_bytes("res://assets/world/mask.bin")).save_webp_to_buffer(false))
	for n in ["lakes", "outer", "road", "far_h", "trees", "boulders", "stones"]: save(n, FileAccess.get_file_as_bytes("res://assets/world/%s.bin" % n).compress(FileAccess.COMPRESSION_ZSTD))
	print("total %.1f MB" % (total / 1048576.0)); quit()

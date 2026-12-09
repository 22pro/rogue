extends RefCounted

const ContentScript = preload("res://scripts/content.gd")
const SPRITE_DIR := "res://assets/sprites/"
const ICON_DIR := "res://assets/icons/"

static var _font: Font
static var _theme: Theme


static func font() -> Font:
	if _font != null:
		return _font
	var loaded := FontFile.new()
	var err := loaded.load_dynamic_font("res://assets/fonts/wqy-microhei.ttc")
	if err != OK:
		push_error("中文字体加载失败：%s" % err)
		_font = ThemeDB.fallback_font
	else:
		_font = loaded
	return _font


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var made := Theme.new()
	made.default_font = font()
	made.default_font_size = 18
	var normal := _box(Color("2a3348"), Color("3d4a66"))
	var hover := _box(Color("36425c"), Color("d7c39a"))
	var pressed := _box(Color("222838"), Color("d7c39a"))
	var disabled := _box(Color("232733"), Color("3a3e4a"))
	made.set_stylebox("normal", "Button", normal)
	made.set_stylebox("hover", "Button", hover)
	made.set_stylebox("pressed", "Button", pressed)
	made.set_stylebox("disabled", "Button", disabled)
	made.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	made.set_color("font_color", "Button", Color("f3ecdf"))
	made.set_color("font_hover_color", "Button", Color("fff8ea"))
	made.set_color("font_pressed_color", "Button", Color("fff8ea"))
	made.set_color("font_disabled_color", "Button", Color("7d7a86"))
	made.set_color("font_color", "Label", Color("f3ecdf"))
	_theme = made
	return made


static func page(host: Control) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 28
	scroll.offset_top = 18
	scroll.offset_right = -28
	scroll.offset_bottom = -18
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	host.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 12)
	scroll.add_child(box)
	return box


static func label(text: String, size := 18, color := Color("f3ecdf")) -> Label:
	var node := Label.new()
	node.text = text
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", color)
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return node


static func button(text: String) -> Button:
	var node := Button.new()
	node.text = text
	node.custom_minimum_size = Vector2(0, 46)
	return node


static func row(separation := 10) -> HBoxContainer:
	var node := HBoxContainer.new()
	node.add_theme_constant_override("separation", separation)
	return node


static func column(separation := 6) -> VBoxContainer:
	var node := VBoxContainer.new()
	node.add_theme_constant_override("separation", separation)
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return node


static func card(selected := false, rarity := "") -> PanelContainer:
	var node := PanelContainer.new()
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var border := Color("3a4158")
	if selected:
		border = Color("e6c98a")
	elif rarity == "rare":
		border = Color("6ea8ff")
	elif rarity == "epic":
		border = Color("c58cff")
	elif rarity == "common":
		border = Color("8d887c")
	var style := _box(Color("1b2130"), border)
	style.set_content_margin_all(12)
	node.add_theme_stylebox_override("panel", style)
	return node


static func sprite(key: String, size: int) -> TextureRect:
	var node := TextureRect.new()
	var path := SPRITE_DIR + key + ".png"
	if FileAccess.file_exists(path):
		node.texture = load(path)
	node.custom_minimum_size = Vector2(size, size)
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	node.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return node


static func _load_icon_texture(candidates: PackedStringArray) -> Texture2D:
	for key in candidates:
		if key == "":
			continue
		var path := ICON_DIR + key + ".png"
		if ResourceLoader.exists(path):
			var loaded = load(path)
			if loaded is Texture2D:
				return loaded
		if FileAccess.file_exists(path):
			var bytes := FileAccess.get_file_as_bytes(path)
			if not bytes.is_empty():
				var img := Image.new()
				if img.load_png_from_buffer(bytes) == OK and not img.is_empty():
					return ImageTexture.create_from_image(img)
	return null


static func _icon_frame(child: Control, fill: Color, border: Color, size: int) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(3)
	frame.add_theme_stylebox_override("panel", style)
	child.custom_minimum_size = Vector2(size, size)
	frame.add_child(child)
	return frame


static func _make_texture_box(texture: Texture2D, border: Color, size: int) -> Control:
	var node := TextureRect.new()
	node.texture = texture
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	node.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return _icon_frame(node, Color("141926"), border, size)


static func _make_swatch(color: Color, size: int, badge := "", empty := false) -> Control:
	var fill := Color("161b27") if empty else color.lerp(Color("1b2130"), 0.55)
	var center := CenterContainer.new()
	if badge != "":
		var mark := Label.new()
		mark.text = badge
		mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		mark.add_theme_font_size_override("font_size", maxi(12, int(size * 0.45)))
		mark.add_theme_color_override("font_color", Color("8d8794") if empty else Color("f3ecdf"))
		center.add_child(mark)
	return _icon_frame(center, fill, color, size)


static func icon_from_candidates(candidates: PackedStringArray, color: Color, size := 32, badge := "", empty := false) -> Control:
	var texture := _load_icon_texture(candidates)
	if texture != null:
		return _make_texture_box(texture, color, size)
	return _make_swatch(color, size, badge, empty)


static func empty_slot_swatch(size := 32) -> Control:
	return _make_swatch(Color("3a4158"), size, "空", true)


static func icon_or_swatch(icon_key: String, color: Color, size := 32, badge := "") -> Control:
	var candidates := PackedStringArray()
	if icon_key != "":
		candidates.append(icon_key)
	return icon_from_candidates(candidates, color, size, badge, false)


static func weapon_icon(weapon: Dictionary, size := 64) -> Control:
	return icon_from_candidates(ContentScript.icon_candidates(weapon), Color("d2c07a"), size, "武")


static func link_swatch(item: Dictionary, size := 32) -> Control:
	return icon_from_candidates(ContentScript.icon_candidates(item), rarity_color(str(item.get("rarity", ""))), size, "连")


static func passive_swatch(item: Dictionary, size := 32) -> Control:
	return icon_from_candidates(ContentScript.icon_candidates(item), passive_color(str(item.get("rarity", ""))), size, "被")


static func rarity_name(rarity: String) -> String:
	match rarity:
		"common":
			return "普通"
		"rare":
			return "稀有"
		"epic":
			return "史诗"
		_:
			return ""


static func rarity_color(rarity: String) -> Color:
	match rarity:
		"rare":
			return Color("6ea8ff")
		"epic":
			return Color("c58cff")
		_:
			return Color("c2b398")


static func passive_color(rarity: String) -> Color:
	match rarity:
		"rare":
			return Color("7dbaa0")
		"epic":
			return Color("d0a0c8")
		_:
			return Color("8fbf8a")


static func percent(value: float) -> String:
	return "%d%%" % int(round(value * 100.0))


static func seconds(value: float) -> String:
	return "%.2f 秒" % value


static func plate(child: Control, tint: Color) -> PanelContainer:
	var node := PanelContainer.new()
	var style := _box(tint, Color("00000000"))
	style.set_content_margin_all(8)
	node.add_theme_stylebox_override("panel", style)
	node.add_child(child)
	return node


static func _box(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(4)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	return style

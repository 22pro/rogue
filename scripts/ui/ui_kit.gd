extends RefCounted

const ContentScript = preload("res://scripts/content.gd")
const ItemArtScript = preload("res://scripts/ui/item_art.gd")
const RichTooltipScript = preload("res://scripts/ui/rich_tooltip.gd")
const SPRITE_DIR := "res://assets/sprites/"
const ICON_DIR := "res://assets/icons/"

static var _font: Font
static var _theme: Theme


static func db() -> Content:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		var gd := tree.root.get_node_or_null("GameData")
		if gd != null:
			return gd.db
	return null


static func meta_node() -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		return tree.root.get_node_or_null("MetaState")
	return null


static func font() -> Font:
	if _font != null:
		return _font
	var fpath := "res://assets/fonts/wqy-microhei.ttc"
	if ResourceLoader.exists(fpath):
		var res = load(fpath)
		if res is Font:
			_font = res
			return _font
	var loaded := FontFile.new()
	var err := loaded.load_dynamic_font(fpath)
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
	made.default_font_size = 17
	var normal := _box(Color(0.14, 0.17, 0.25, 0.94), Color("3c4764"))
	var hover := _box(Color(0.20, 0.25, 0.36, 0.98), Color("e5c888"))
	var pressed := _box(Color(0.10, 0.12, 0.18, 0.98), Color("e5c888"))
	var disabled := _box(Color(0.11, 0.13, 0.18, 0.72), Color("323747"))
	made.set_stylebox("normal", "Button", normal)
	made.set_stylebox("hover", "Button", hover)
	made.set_stylebox("pressed", "Button", pressed)
	made.set_stylebox("disabled", "Button", disabled)
	made.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	made.set_color("font_color", "Button", Color("f3ecdf"))
	made.set_color("font_hover_color", "Button", Color("fff8ea"))
	made.set_color("font_pressed_color", "Button", Color("fff8ea"))
	made.set_color("font_disabled_color", "Button", Color("726f7c"))
	made.set_color("font_color", "Label", Color("f3ecdf"))
	_theme = made
	return made


static func page(host: Control) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 24
	scroll.offset_top = 14
	scroll.offset_right = -24
	scroll.offset_bottom = -14
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	host.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 10)
	scroll.add_child(box)
	return box


static func label(text: String, size := 17, color := Color("f3ecdf")) -> Label:
	var node := RichTooltipScript.TooltipLabel.new()
	node.text = text
	node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", color)
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return node


static func label_fit(text: String, size := 16, color := Color("f3ecdf")) -> Label:
	var node := Label.new()
	node.text = text
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color", color)
	return node


static func play_sfx(id: String) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null:
		var sfx := tree.root.get_node_or_null("SfxPlayer")
		if sfx != null and sfx.has_method("play"):
			sfx.play(id)


static func button(text: String, min_height := 42) -> Button:
	var node := RichTooltipScript.TooltipButton.new()
	node.text = text
	node.custom_minimum_size = Vector2(0, min_height)
	node.focus_mode = Control.FOCUS_NONE
	node.pressed.connect(func(): play_sfx("click"))
	return node


static func row(separation := 10) -> HBoxContainer:
	var node := RichTooltipScript.TooltipRow.new()
	node.add_theme_constant_override("separation", separation)
	return node


static func column(separation := 6) -> VBoxContainer:
	var node := VBoxContainer.new()
	node.add_theme_constant_override("separation", separation)
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return node


static func card(selected := false, rarity := "") -> PanelContainer:
	var node := RichTooltipScript.TooltipPanel.new()
	node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var border := Color("3a4158")
	if selected:
		border = Color("f2d08b")
	elif rarity != "":
		border = rarity_color(rarity)
	var bg := Color(0.11, 0.14, 0.21, 0.94) if selected else Color(0.09, 0.11, 0.16, 0.90)
	var style := _box(bg, border)
	style.set_content_margin_all(10)
	node.add_theme_stylebox_override("panel", style)
	return node


static func badge(text: String, color := Color("f3ecdf"), bg := Color(0.14, 0.17, 0.25, 0.95)) -> PanelContainer:
	var node := PanelContainer.new()
	node.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	node.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = color.darkened(0.25)
	style.set_border_width_all(1)
	style.set_corner_radius_all(4)
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 2
	style.content_margin_bottom = 2
	node.add_theme_stylebox_override("panel", style)
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", color)
	node.add_child(lbl)
	return node


static func sprite(key: String, size: int) -> TextureRect:
	var node := TextureRect.new()
	var path := SPRITE_DIR + key + ".png"
	if ResourceLoader.exists(path) or FileAccess.file_exists(path):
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


static func _icon_frame(child: Control, fill: Color, border: Color, size: int, border_w := 2, corner := 4) -> PanelContainer:
	var frame := RichTooltipScript.TooltipPanel.new()
	frame.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(border_w)
	style.set_corner_radius_all(corner)
	style.set_content_margin_all(3)
	frame.add_theme_stylebox_override("panel", style)
	child.custom_minimum_size = Vector2(size, size)
	frame.add_child(child)
	return frame


static func _make_texture_box(texture: Texture2D, border: Color, size: int, border_w := 2, corner := 4, fill := Color("141926")) -> Control:
	var node := TextureRect.new()
	node.texture = texture
	node.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	node.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	node.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return _icon_frame(node, fill, border, size, border_w, corner)


static func _make_swatch(color: Color, size: int, badge_txt := "", empty := false) -> Control:
	var fill := Color("161b27") if empty else color.lerp(Color("161b26"), 0.65)
	var center := CenterContainer.new()
	if badge_txt != "":
		var mark := Label.new()
		mark.text = badge_txt
		mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		mark.add_theme_font_size_override("font_size", maxi(13, int(round(float(size) * 0.46))))
		mark.add_theme_color_override("font_color", Color("8d8794") if empty else color.lightened(0.35))
		center.add_child(mark)
	return _icon_frame(center, fill, color, size)


static func icon_from_candidates(candidates: PackedStringArray, color: Color, size := 36, badge_txt := "", empty := false) -> Control:
	var texture := _load_icon_texture(candidates)
	if texture != null:
		return _make_texture_box(texture, color, size)
	return _make_swatch(color, size, badge_txt, empty)


static func empty_slot_swatch(size := 36) -> Control:
	return _make_texture_box(ItemArtScript.empty_slot_texture(), Color("3a4158"), size)


static func weapon_icon(weapon: Dictionary, size := 56) -> Control:
	var r := str(weapon.get("rarity", "white"))
	var tex := ItemArtScript.texture_for(weapon, "weapon")
	# 武器采用粗金属厚框，区别于方形术式与圆形遗物
	return _make_texture_box(tex, rarity_color(r).lightened(0.12), size, 3, 6, Color("1c202e"))


static func link_swatch(item: Dictionary, size := 36) -> Control:
	var r := str(item.get("rarity", "white"))
	var tex := ItemArtScript.texture_for(item, "link")
	# 术式采用方形符文框
	return _make_texture_box(tex, rarity_color(r), size, 2, 3, Color("11192a"))


static func passive_swatch(item: Dictionary, size := 36) -> Control:
	var r := str(item.get("rarity", "white"))
	var tex := ItemArtScript.texture_for(item, "passive")
	# 遗物采用圆形徽章框
	return _make_texture_box(tex, passive_color(r), size, 2, maxi(size / 2, 14), Color("1e1528"))


static func rarity_name(rarity: String) -> String:
	match rarity:
		"white", "common":
			return "常物"
		"green":
			return "异物"
		"blue", "rare":
			return "秘物"
		"purple", "epic":
			return "诡器"
		"orange":
			return "禁忌"
		"red":
			return "不可名状"
		_:
			return "常物"


static func rarity_color(rarity: String) -> Color:
	match rarity:
		"green":
			return Color("68cc7d")
		"blue", "rare":
			return Color("5ea8ff")
		"purple", "epic":
			return Color("c384ff")
		"orange":
			return Color("ff9c42")
		"red":
			return Color("ff4f5e")
		_:
			return Color("d8d2c5")


static func passive_color(rarity: String) -> Color:
	return rarity_color(rarity)


static func archetype_text(item: Dictionary) -> String:
	var archs = item.get("archetypes", [])
	if not (archs is Array) or archs.is_empty():
		return ""
	var names: PackedStringArray = []
	for a in archs:
		var k := str(a)
		names.append(str(LootSystem.ARCHETYPE_NAMES.get(k, k)))
	return " · ".join(names)


static func percent(value: float) -> String:
	return "%d%%" % int(round(value * 100.0))


static func seconds(value: float) -> String:
	return "%.2f 秒" % value


static func plate(child: Control, tint: Color) -> PanelContainer:
	var node := PanelContainer.new()
	var style := _box(tint, Color("383f54"))
	style.set_content_margin_all(6)
	node.add_theme_stylebox_override("panel", style)
	node.add_child(child)
	return node


static func _box(fill: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(2)
	style.set_corner_radius_all(5)
	style.content_margin_left = 12
	style.content_margin_right = 12
	style.content_margin_top = 7
	style.content_margin_bottom = 7
	return style

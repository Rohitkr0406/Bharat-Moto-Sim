extends SceneTree

## Renders 4 crisp HarfBuzz-shaped Hindi (Devanagari) & Hinglish shop signboards
## using Godot's native TextServerAdvanced + Windows Nirmala.ttc font so every
## matra and conjunct renders cleanly without Pillow/raqm breakage.
## Outputs:
##   - docs/phase1a1/hindi_signs_raw.png       (512x512 stacked 4 signs x 128px)
##   - docs/phase1a1/hindi_signs_emit_raw.png  (512x512 dusk backlit emission)

const OUT_RAW := "res://assets/textures/modular/hindi_signs_raw.png"
const OUT_EMIT := "res://assets/textures/modular/hindi_signs_emit_raw.png"
const FONT_PATH := "C:/Windows/Fonts/Nirmala.ttc"


func _init() -> void:
	call_deferred("_run")


func _load_font(bold: bool) -> Font:
	var ff := FontFile.new()
	var err := ff.load_dynamic_font(FONT_PATH)
	if err != OK:
		printerr("Failed to load Nirmala.ttc: %d" % err)
		return ThemeDB.fallback_font
	var fv := FontVariation.new()
	fv.base_font = ff
	if bold:
		fv.variation_embolden = 0.65
	return fv


func _build_panel(emit_mode: bool) -> Control:
	var panel := Control.new()
	panel.custom_minimum_size = Vector2(512, 512)
	panel.size = Vector2(512, 512)

	var f_hi := _load_font(true)
	var f_sub := _load_font(false)

	var signs: Array[Dictionary] = [
		{
			"title": "वर्मा किराना",
			"sub": "General Store • कदमकुआँ",
			"bg": Color8(24, 52, 112),
			"border": Color8(232, 232, 224),
			"fg": Color8(248, 206, 52),
			"fg2": Color8(236, 238, 232),
		},
		{
			"title": "शर्मा हार्डवेयर & पेंट्स",
			"sub": "Pipes • Tools • दलदली रोड",
			"bg": Color8(142, 34, 30),
			"border": Color8(248, 204, 96),
			"fg": Color8(250, 244, 226),
			"fg2": Color8(250, 212, 116),
		},
		{
			"title": "कदमकुआँ मेडिकल",
			"sub": "Chemist • 24 Hr दवा दुकान",
			"bg": Color8(22, 92, 56),
			"border": Color8(216, 240, 210),
			"fg": Color8(248, 250, 246),
			"fg2": Color8(212, 238, 206),
		},
		{
			"title": "गुप्ता स्टेशनर्स",
			"sub": "Books • Xerox • कॉपी",
			"bg": Color8(194, 142, 30),
			"border": Color8(48, 36, 24),
			"fg": Color8(28, 30, 38),
			"fg2": Color8(56, 38, 22),
		},
	]

	for i: int in range(signs.size()):
		var s: Dictionary = signs[i]
		var y0 := i * 128
		var bg_rect := ColorRect.new()
		bg_rect.position = Vector2(0, y0)
		bg_rect.size = Vector2(512, 128)
		var bg_col: Color = s["bg"]
		if emit_mode:
			bg_rect.color = Color(bg_col.r * 0.42 + 0.08, bg_col.g * 0.40 + 0.06, bg_col.b * 0.36 + 0.04)
		else:
			bg_rect.color = bg_col
		panel.add_child(bg_rect)

		if not emit_mode:
			var border_frame := ReferenceRect.new()
			border_frame.position = Vector2(9, y0 + 9)
			border_frame.size = Vector2(494, 110)
			border_frame.border_color = s["border"]
			border_frame.border_width = 3.0
			border_frame.editor_only = false
			panel.add_child(border_frame)

		var t_lbl := Label.new()
		t_lbl.position = Vector2(22, y0 + 10)
		t_lbl.size = Vector2(468, 66)
		t_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		t_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		t_lbl.text = str(s["title"])
		t_lbl.add_theme_font_override("font", f_hi)
		t_lbl.add_theme_font_size_override("font_size", 42)
		var fg_c: Color = s["fg"]
		t_lbl.add_theme_color_override("font_color", fg_c if not emit_mode else fg_c.lightened(0.15))
		panel.add_child(t_lbl)

		var s_lbl := Label.new()
		s_lbl.position = Vector2(22, y0 + 76)
		s_lbl.size = Vector2(468, 38)
		s_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		s_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		s_lbl.text = str(s["sub"])
		s_lbl.add_theme_font_override("font", f_sub)
		s_lbl.add_theme_font_size_override("font_size", 22)
		var fg2_c: Color = s["fg2"]
		s_lbl.add_theme_color_override("font_color", fg2_c if not emit_mode else fg2_c * 0.72)
		panel.add_child(s_lbl)

	return panel


func _render_to_png(emit_mode: bool, out_path: String) -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(512, 512)
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.add_child(_build_panel(emit_mode))
	root.add_child(vp)
	for _f: int in range(6):
		await process_frame
	var img := vp.get_texture().get_image()
	var abs_p := ProjectSettings.globalize_path(out_path)
	DirAccess.make_dir_recursive_absolute(abs_p.get_base_dir())
	var err := img.save_png(abs_p)
	print("[HINDI SIGN] Saved %s (err=%d, %dx%d)" % [out_path, err, img.get_width(), img.get_height()])
	vp.queue_free()
	await process_frame


func _run() -> void:
	await _render_to_png(false, OUT_RAW)
	await _render_to_png(true, OUT_EMIT)
	quit(0)

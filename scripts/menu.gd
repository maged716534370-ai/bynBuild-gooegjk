class_name MainMenu
extends Control
## Arabic RTL main menu (new game, continue, missions, settings, save management, info, credits).

signal new_game(mission_idx: int)
signal continue_game(slot: int)

var missions: Array = []
var _box: VBoxContainer

static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 24
	for st in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = {"normal": Color(0.35, 0.2, 0.1, 0.95), "hover": Color(0.5, 0.3, 0.12, 1), "pressed": Color(0.7, 0.45, 0.15, 1), "focus": Color(0.35, 0.2, 0.1, 0.95)}[st]
		sb.set_corner_radius_all(10)
		sb.set_border_width_all(2)
		sb.border_color = Color(0.9, 0.75, 0.4)
		sb.content_margin_left = 20
		sb.content_margin_right = 20
		sb.content_margin_top = 12
		sb.content_margin_bottom = 12
		t.set_stylebox(st, "Button", sb)
	t.set_color("font_color", "Button", Color(1, 0.95, 0.8))
	t.set_color("font_color", "Label", Color(1, 0.95, 0.85))
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(0.08, 0.06, 0.04, 0.92)
	panel.set_corner_radius_all(14)
	t.set_stylebox("panel", "PanelContainer", panel)
	return t

func _ready() -> void:
	theme = make_theme()
	layout_direction = Control.LAYOUT_DIRECTION_RTL
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.22, 0.14, 0.08)
	add_child(bg)
	var pan := PanelContainer.new()
	pan.set_anchors_preset(Control.PRESET_CENTER)
	pan.custom_minimum_size = Vector2(620, 0)
	pan.grow_horizontal = Control.GROW_DIRECTION_BOTH
	pan.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(pan)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(600, 560)
	pan.add_child(sc)
	_box = VBoxContainer.new()
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.add_theme_constant_override("separation", 10)
	sc.add_child(_box)
	show_main()

func _clear() -> void:
	for c in _box.get_children():
		c.queue_free()

func _title(text: String, size := 40) -> void:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
	_box.add_child(l)

func _btn(text: String, cb: Callable, parent: Node = null) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(cb)
	(parent if parent else _box).add_child(b)
	return b

func show_main() -> void:
	_clear()
	_title("معركة اليمن")
	var sub := Label.new()
	sub.text = "Yemen Battle 3D"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(sub)
	_btn("بدء لعبة جديدة", func(): new_game.emit(0))
	var last := SaveSystem.any_save()
	var cont := _btn("متابعة اللعب", func(): continue_game.emit(SaveSystem.any_save()))
	cont.disabled = last < 0
	_btn("اختيار المهمة", show_missions)
	_btn("الإعدادات", show_settings)
	_btn("إدارة الحفظ", show_saves)
	_btn("معلومات اللعبة", show_info)
	_btn("حقوق المطور", show_credits)

func show_missions() -> void:
	_clear()
	_title("اختيار المهمة", 32)
	for i in missions.size():
		var idx := i
		_btn("%d) %s" % [i + 1, missions[i]["title"]], func(): new_game.emit(idx))
	_btn("رجوع", show_main)

func show_settings() -> void:
	_clear()
	_title("الإعدادات", 32)
	build_settings(_box)
	_btn("رجوع", show_main)

static func build_settings(parent: Control) -> void:
	var tabs := TabContainer.new()
	tabs.custom_minimum_size = Vector2(560, 320)
	parent.add_child(tabs)
	# graphics
	var g := VBoxContainer.new()
	g.name = "الرسومات"
	tabs.add_child(g)
	var l := Label.new()
	l.text = "جودة الرسومات"
	g.add_child(l)
	var ob := OptionButton.new()
	for n in Settings.QUALITY_NAMES:
		ob.add_item(n)
	ob.selected = Settings.quality
	ob.item_selected.connect(func(i: int): Settings.set_quality(i))
	g.add_child(ob)
	var info := Label.new()
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.text = "التلقائي: يختار الجودة حسب الجهاز ثم يعدّلها أثناء اللعب وفق معدل الإطارات."
	g.add_child(info)
	# audio
	var a := VBoxContainer.new()
	a.name = "الصوت"
	tabs.add_child(a)
	_slider(a, "الصوت العام", Settings.master_volume, 0.0, 1.0, _set_master)
	_slider(a, "المؤثرات", Settings.sfx_volume, 0.0, 1.0, _set_sfx)
	# controls
	var c := VBoxContainer.new()
	c.name = "التحكم"
	tabs.add_child(c)
	_slider(c, "حساسية الكاميرا", Settings.look_sensitivity, 0.3, 3.0, _set_look)
	var k := Label.new()
	k.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	k.text = "اللمس: عصا يسار للحركة، اسحب يمين لتدوير الكاميرا. لوحة المفاتيح: WASD حركة، Space قفز، Shift جري، C انحناء، F نار، Z تصويب، R تلقيم، E تفاعل، Q تبديل، G إسقاط."
	c.add_child(k)

static func _set_master(v: float) -> void:
	Settings.master_volume = v
	Settings.apply_audio()
	Settings.save_settings()

static func _set_sfx(v: float) -> void:
	Settings.sfx_volume = v
	Settings.save_settings()

static func _set_look(v: float) -> void:
	Settings.look_sensitivity = v
	Settings.save_settings()

func _delete_slot(slot: int) -> void:
	SaveSystem.delete_slot(slot)
	show_saves()

static func _slider(parent: Control, text: String, value: float, mn: float, mx: float, cb: Callable) -> void:
	var l := Label.new()
	l.text = text
	parent.add_child(l)
	var s := HSlider.new()
	s.min_value = mn
	s.max_value = mx
	s.step = 0.05
	s.value = value
	s.custom_minimum_size = Vector2(400, 36)
	s.value_changed.connect(cb)
	parent.add_child(s)

func show_saves() -> void:
	_clear()
	_title("إدارة الحفظ", 32)
	for s in SaveSystem.SLOTS:
		var slot := s
		var row := HBoxContainer.new()
		_box.add_child(row)
		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var info := SaveSystem.slot_info(slot)
		if info.is_empty():
			lbl.text = "الخانة %d: فارغة" % (slot + 1)
		else:
			lbl.text = "الخانة %d: %s — صحة %d" % [slot + 1, Time.get_datetime_string_from_unix_time(int(info.get("time", 0))), int(info.get("health", 0))]
		row.add_child(lbl)
		var load_b := _btn("تحميل", func(): continue_game.emit(slot), row)
		load_b.disabled = info.is_empty()
		var del_b := _btn("حذف", _delete_slot.bind(slot), row)
		del_b.disabled = info.is_empty()
	_btn("رجوع", show_main)

func show_info() -> void:
	_clear()
	_title("معلومات اللعبة", 32)
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(560, 0)
	l.text = "معركة اليمن (Yemen Battle 3D) — المرحلة الأولى: لعبة فردية تعمل دون إنترنت.\nاستكشف صنعاء القديمة وشبام والقرى الجبلية، ادخل المباني، اجمع الأسلحة واخلص المهمات.\nالإصدار 1.0.0 — Godot 4.4.1."
	_box.add_child(l)
	_btn("رجوع", show_main)

func show_credits() -> void:
	_clear()
	_title("حقوق المطور", 32)
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(560, 0)
	l.text = "تطوير وحقوق الملكية © عصام ماجد رشاد\nجميع المجسمات والأصوات والخامات في هذه النسخة مُولَّدة برمجياً (أصلية) ولا تعتمد على موارد خارجية."
	_box.add_child(l)
	_btn("رجوع", show_main)
